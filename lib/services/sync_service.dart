import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import '../models/wifi_scan_record.dart';
import '../models/manual_report.dart';
import 'local_db_helper.dart';

/// Background sync service that detects connectivity changes and batches
/// un-synced SQLite records (both automated telemetry and manual community reports)
/// to Firebase Firestore.
///
/// Design principles (SRS §3.1.3, §4.3, §4.4):
/// - **Offline-first**: All data is written to SQLite first.
/// - **Batch upload**: Telemetry and manual reports are uploaded in configurable
///   batches using Firestore WriteBatch to minimise write costs and latency.
/// - **Automatic retry**: Connectivity recovery automatically triggers sync;
///   transient failures retry with exponential back-off.
class SyncService {
  final LocalDbHelper _dbHelper;
  final FirebaseFirestore _firestore;
  final Connectivity _connectivity;

  /// Maximum records per Firestore batch write (Firestore limit is 500).
  static const int _batchSize = 50;

  /// Firestore collection names.
  static const String _telemetryCollection = 'wifi_scans';
  static const String _manualReportsCollection = 'manual_reports';

  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _isSyncing = false;
  Timer? _retryTimer;
  int _retryCount = 0;
  static const int _maxRetries = 5;

  SyncService({
    LocalDbHelper? dbHelper,
    FirebaseFirestore? firestore,
    Connectivity? connectivity,
  })  : _dbHelper = dbHelper ?? LocalDbHelper.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _connectivity = connectivity ?? Connectivity();

  /// Start listening for connectivity changes.
  void startListening() {
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      _onConnectivityChanged,
    );
    // Initial sync check in case device is already online
    _attemptSync();
  }

  /// Stop listening and cancel pending retries.
  void stopListening() {
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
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

    if (hasConnection) {
      _retryCount = 0;
      _attemptSync();
    }
  }

  /// Trigger a sync cycle. Concurrency guard prevents duplicate overlapping cycles.
  Future<void> _attemptSync() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      await _syncAllBatches();
      _retryCount = 0;
    } catch (e) {
      debugPrint('SyncService: sync failed – $e');
      _scheduleRetry();
    } finally {
      _isSyncing = false;
    }
  }

  /// Drain all pending telemetry and manual reports from SQLite to Firestore.
  Future<void> _syncAllBatches() async {
    // 1. Sync automated telemetry records
    while (true) {
      final records = await _dbHelper.getUnsyncedRecords(limit: _batchSize);
      if (records.isEmpty) break;
      await _uploadTelemetryBatch(records);
    }

    // 2. Sync manual community reports (SRS §3.1.2)
    while (true) {
      final reports = await _dbHelper.getUnsyncedManualReports(limit: _batchSize);
      if (reports.isEmpty) break;
      await _uploadManualReportsBatch(reports);
    }
  }

  /// Batch upload telemetry records to Firestore and update local sync flags.
  Future<void> _uploadTelemetryBatch(List<WifiScanRecord> records) async {
    final batch = _firestore.batch();

    for (final record in records) {
      final docRef = _firestore.collection(_telemetryCollection).doc();
      batch.set(docRef, record.toFirestoreMap());
    }

    await batch.commit();

    final syncedIds = records
        .where((r) => r.id != null)
        .map((r) => r.id!)
        .toList();
    await _dbHelper.markAsSynced(syncedIds);

    debugPrint('SyncService: synced ${records.length} telemetry records');
  }

  /// Batch upload manual reports to Firestore and update local sync flags.
  Future<void> _uploadManualReportsBatch(List<ManualReport> reports) async {
    final batch = _firestore.batch();

    for (final report in reports) {
      final docRef = _firestore.collection(_manualReportsCollection).doc();
      batch.set(docRef, report.toFirestoreMap());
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
      debugPrint('SyncService: max retries reached, waiting for next connection event');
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
