import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import '../models/wifi_scan_record.dart';
import '../models/manual_report.dart';
import 'local_db_helper.dart';

/// Live snapshot of the offline-first synchronization engine (PB10 & PB11).
class SyncStatusSnapshot {
  final bool isOnline;
  final bool isSyncing;
  final int pendingTelemetryCount;
  final int pendingReportsCount;
  final int totalTelemetryCount;
  final int totalReportsCount;
  final int syncedThisSession;
  final DateTime? lastSyncedAt;
  final String? lastError;

  const SyncStatusSnapshot({
    this.isOnline = false,
    this.isSyncing = false,
    this.pendingTelemetryCount = 0,
    this.pendingReportsCount = 0,
    this.totalTelemetryCount = 0,
    this.totalReportsCount = 0,
    this.syncedThisSession = 0,
    this.lastSyncedAt,
    this.lastError,
  });

  int get totalPending => pendingTelemetryCount + pendingReportsCount;

  SyncStatusSnapshot copyWith({
    bool? isOnline,
    bool? isSyncing,
    int? pendingTelemetryCount,
    int? pendingReportsCount,
    int? totalTelemetryCount,
    int? totalReportsCount,
    int? syncedThisSession,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) {
    return SyncStatusSnapshot(
      isOnline: isOnline ?? this.isOnline,
      isSyncing: isSyncing ?? this.isSyncing,
      pendingTelemetryCount:
          pendingTelemetryCount ?? this.pendingTelemetryCount,
      pendingReportsCount: pendingReportsCount ?? this.pendingReportsCount,
      totalTelemetryCount: totalTelemetryCount ?? this.totalTelemetryCount,
      totalReportsCount: totalReportsCount ?? this.totalReportsCount,
      syncedThisSession: syncedThisSession ?? this.syncedThisSession,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Background sync service that detects connectivity changes and batches
/// un-synced SQLite records (both automated telemetry and manual community reports)
/// to Firebase Firestore.
///
/// Design principles (SRS §3.1.3, §4.3, §4.4, US10, US11):
/// - **Offline-first**: All data is written to SQLite first.
/// - **Idempotent Batch Upload**: Uses each record's `recordId` UUID as the
///   Firestore document ID inside a `WriteBatch` so retries never create duplicates.
/// - **Shared Collection Contract**: Writes telemetry to `telemetry` (matching
///   `whms-web/src/hooks/useTelemetryData.js`) and reports to `manual_reports`.
class SyncService {
  final LocalDbHelper _dbHelper;
  final FirebaseFirestore _firestore;
  final Connectivity _connectivity;

  /// Singleton instance for app-wide coordination.
  static final SyncService instance = SyncService();

  /// Maximum records per Firestore batch write (Firestore limit is 500).
  static const int _batchSize = 50;

  /// Firestore collection names aligned with `whms-web`.
  static const String _telemetryCollection = 'telemetry';
  static const String _manualReportsCollection = 'manual_reports';

  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  StreamSubscription<void>? _dbChangeSubscription;
  bool _isSyncing = false;
  Timer? _retryTimer;
  int _retryCount = 0;
  static const int _maxRetries = 5;

  final StreamController<SyncStatusSnapshot> _statusController =
      StreamController<SyncStatusSnapshot>.broadcast();
  SyncStatusSnapshot _currentStatus = const SyncStatusSnapshot();

  SyncService({
    LocalDbHelper? dbHelper,
    FirebaseFirestore? firestore,
    Connectivity? connectivity,
  })  : _dbHelper = dbHelper ?? LocalDbHelper.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _connectivity = connectivity ?? Connectivity();

  /// Stream of sync status updates for UI screens.
  Stream<SyncStatusSnapshot> get statusStream => _statusController.stream;

  /// Latest status snapshot.
  SyncStatusSnapshot get currentStatus => _currentStatus;

  void _emitStatus(SyncStatusSnapshot next) {
    _currentStatus = next;
    if (!_statusController.isClosed) {
      _statusController.add(next);
    }
  }

  /// Refresh local SQLite queue counts and emit updated snapshot.
  Future<void> refreshCounts() async {
    try {
      final pendingTelemetry = await _dbHelper.getUnsyncedCount();
      final pendingReports = await _dbHelper.getUnsyncedManualReportsCount();
      final totalTelemetry = await _dbHelper.getTotalTelemetryCount();
      final totalReports = await _dbHelper.getTotalManualReportsCount();

      _emitStatus(
        _currentStatus.copyWith(
          pendingTelemetryCount: pendingTelemetry,
          pendingReportsCount: pendingReports,
          totalTelemetryCount: totalTelemetry,
          totalReportsCount: totalReports,
        ),
      );
    } catch (e) {
      debugPrint('SyncService: failed to refresh counts – $e');
    }
  }

  /// Start listening for connectivity and SQLite changes.
  Future<void> startListening() async {
    // Purge synced records older than 7 days to keep local cache clean (SRS §3.1.3)
    try {
      await _dbHelper.purgeSyncedRecords(
        DateTime.now().subtract(const Duration(days: 7)),
      );
    } catch (e) {
      debugPrint('SyncService: cache purge skipped – $e');
    }

    await refreshCounts();

    _dbChangeSubscription?.cancel();
    _dbChangeSubscription = _dbHelper.onDatabaseChanged.listen((_) {
      refreshCounts();
    });

    // Check current connectivity immediately
    try {
      final initialResults = await _connectivity.checkConnectivity();
      _onConnectivityChanged(initialResults);
    } catch (e) {
      debugPrint('SyncService: initial connectivity check failed – $e');
    }

    _connectivitySubscription?.cancel();
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      _onConnectivityChanged,
    );
  }

  /// Stop listening and cancel pending retries.
  void stopListening() {
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    _dbChangeSubscription?.cancel();
    _dbChangeSubscription = null;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    final hasConnection = results.any(
      (r) =>
          r == ConnectivityResult.wifi ||
          r == ConnectivityResult.mobile ||
          r == ConnectivityResult.ethernet,
    );

    _emitStatus(_currentStatus.copyWith(isOnline: hasConnection));

    if (hasConnection) {
      _retryCount = 0;
      _attemptSync();
    }
  }

  /// Trigger a sync cycle. Concurrency guard prevents duplicate overlapping cycles.
  Future<void> _attemptSync() async {
    if (_isSyncing) return;
    _isSyncing = true;
    await refreshCounts();

    if (_currentStatus.totalPending == 0) {
      _isSyncing = false;
      return;
    }

    _emitStatus(_currentStatus.copyWith(isSyncing: true, clearError: true));

    try {
      final uploaded = await _syncAllBatches();
      _retryCount = 0;
      await refreshCounts();
      _emitStatus(
        _currentStatus.copyWith(
          isSyncing: false,
          syncedThisSession: _currentStatus.syncedThisSession + uploaded,
          lastSyncedAt: uploaded > 0
              ? DateTime.now()
              : _currentStatus.lastSyncedAt,
          clearError: true,
        ),
      );
    } catch (e) {
      debugPrint('SyncService: sync failed – $e');
      await refreshCounts();
      _emitStatus(
        _currentStatus.copyWith(
          isSyncing: false,
          lastError: 'Cloud sync deferred (offline or unreachable)',
        ),
      );
      _scheduleRetry();
    } finally {
      _isSyncing = false;
    }
  }

  /// Drain all pending telemetry and manual reports from SQLite to Firestore.
  Future<int> _syncAllBatches() async {
    int totalUploaded = 0;

    // 1. Sync automated telemetry records to `telemetry` collection
    while (true) {
      final records = await _dbHelper.getUnsyncedRecords(limit: _batchSize);
      if (records.isEmpty) break;
      await _uploadTelemetryBatch(records);
      totalUploaded += records.length;
    }

    // 2. Sync manual community reports to `manual_reports` collection
    while (true) {
      final reports = await _dbHelper.getUnsyncedManualReports(
        limit: _batchSize,
      );
      if (reports.isEmpty) break;
      await _uploadManualReportsBatch(reports);
      totalUploaded += reports.length;
    }

    return totalUploaded;
  }

  /// Batch upload telemetry records to Firestore using deterministic `recordId`
  /// document IDs to prevent duplicates on retry (US11).
  Future<void> _uploadTelemetryBatch(List<WifiScanRecord> records) async {
    final batch = _firestore.batch();

    for (final record in records) {
      final docRef = _firestore
          .collection(_telemetryCollection)
          .doc(record.recordId);
      batch.set(docRef, record.toFirestoreMap(), SetOptions(merge: true));
    }

    await batch.commit();

    final syncedIds = records
        .where((r) => r.id != null)
        .map((r) => r.id!)
        .toList();
    await _dbHelper.markAsSynced(syncedIds);

    debugPrint('SyncService: synced ${records.length} telemetry records');
  }

  /// Batch upload manual reports to Firestore using deterministic `recordId`
  /// document IDs to prevent duplicates on retry (US11).
  Future<void> _uploadManualReportsBatch(List<ManualReport> reports) async {
    final batch = _firestore.batch();

    for (final report in reports) {
      final docRef = _firestore
          .collection(_manualReportsCollection)
          .doc(report.recordId);
      batch.set(docRef, report.toFirestoreMap(), SetOptions(merge: true));
    }

    await batch.commit();

    final syncedIds = reports
        .where((r) => r.id != null)
        .map((r) => r.id!)
        .toList();
    await _dbHelper.markManualReportsAsSynced(syncedIds);

    debugPrint('SyncService: synced ${reports.length} manual reports');
  }

  /// Schedule exponential back-off retry upon network failure.
  void _scheduleRetry() {
    if (_retryCount >= _maxRetries) {
      debugPrint(
        'SyncService: max retries reached, waiting for next connection event',
      );
      return;
    }

    final delay = Duration(seconds: 2 << _retryCount); // 2, 4, 8, 16, 32 s
    _retryCount++;

    debugPrint('SyncService: retry #$_retryCount in ${delay.inSeconds}s');

    _retryTimer?.cancel();
    _retryTimer = Timer(delay, _attemptSync);
  }

  /// Manually trigger an immediate sync cycle (e.g. from Sync Status screen).
  Future<void> syncNow() async {
    _retryCount = 0;
    await _attemptSync();
  }

  /// Dispose resources.
  void dispose() {
    stopListening();
  }
}
