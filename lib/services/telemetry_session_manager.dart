import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../models/campus_room.dart';
import '../models/wifi_scan_record.dart';
import 'auth_service.dart';
import 'local_db_helper.dart';
import 'wifi_scanner_service.dart';
import 'sync_service.dart';

/// State snapshot of an ongoing telemetry collection session.
///
/// Corresponds to SRS §3.1.1 and §3.3.1 (Telemetry Session Page):
/// Tracks elapsed time, remaining time, current connected SSID,
/// target room metadata, and total samples collected during the session.
class TelemetrySessionState {
  final bool isActive;
  final Duration elapsed;
  final Duration remaining;
  final String? connectedSsid;
  final String? connectedBssid;
  final int? connectedRssi;
  final int totalSamplesCollected;
  final List<WifiScanResult> latestScanResults;
  final String? sessionId;
  final String targetRoom;
  final String targetFloor;
  final String? statusMessage;
  final String? errorMessage;

  const TelemetrySessionState({
    required this.isActive,
    required this.elapsed,
    required this.remaining,
    this.connectedSsid,
    this.connectedBssid,
    this.connectedRssi,
    required this.totalSamplesCollected,
    required this.latestScanResults,
    this.sessionId,
    this.targetRoom = 'Room 501',
    this.targetFloor = '5th Floor',
    this.statusMessage,
    this.errorMessage,
  });

  factory TelemetrySessionState.initial() {
    return const TelemetrySessionState(
      isActive: false,
      elapsed: Duration.zero,
      remaining: Duration.zero,
      connectedSsid: null,
      connectedBssid: null,
      connectedRssi: null,
      totalSamplesCollected: 0,
      latestScanResults: [],
      sessionId: null,
      targetRoom: 'Room 501',
      targetFloor: '5th Floor',
      statusMessage: 'Ready to scan nearby access points.',
      errorMessage: null,
    );
  }

  TelemetrySessionState copyWith({
    bool? isActive,
    Duration? elapsed,
    Duration? remaining,
    String? connectedSsid,
    String? connectedBssid,
    int? connectedRssi,
    int? totalSamplesCollected,
    List<WifiScanResult>? latestScanResults,
    String? sessionId,
    String? targetRoom,
    String? targetFloor,
    String? statusMessage,
    String? errorMessage,
    bool clearError = false,
  }) {
    return TelemetrySessionState(
      isActive: isActive ?? this.isActive,
      elapsed: elapsed ?? this.elapsed,
      remaining: remaining ?? this.remaining,
      connectedSsid: connectedSsid ?? this.connectedSsid,
      connectedBssid: connectedBssid ?? this.connectedBssid,
      connectedRssi: connectedRssi ?? this.connectedRssi,
      totalSamplesCollected:
          totalSamplesCollected ?? this.totalSamplesCollected,
      latestScanResults: latestScanResults ?? this.latestScanResults,
      sessionId: sessionId ?? this.sessionId,
      targetRoom: targetRoom ?? this.targetRoom,
      targetFloor: targetFloor ?? this.targetFloor,
      statusMessage: statusMessage ?? this.statusMessage,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Orchestrates user-initiated telemetry scanning sessions.
///
/// Strictly adheres to SRS §3.1.1 and §3.2.2 (Battery Optimization & Privacy):
/// - Scanning is **strictly user-initiated**.
/// - Executes repeated scans of nearby access points at a defined sample interval.
/// - Automatically terminates after the configured duration (default: 30 seconds)
///   or when manually stopped by the user.
/// - Writes all sampled telemetry directly to SQLite first (offline-first).
/// - Automatically requests background sync upon session completion.
class TelemetrySessionManager {
  static const Uuid _uuid = Uuid();

  final WifiScannerService _scannerService;
  final LocalDbHelper _dbHelper;
  final SyncService _syncService;

  static const Duration defaultSessionDuration = Duration(seconds: 30);
  static const Duration defaultSampleInterval = Duration(seconds: 5);

  Timer? _sessionTimer;
  Timer? _tickTimer;
  bool _isSampling = false;

  final _stateController = StreamController<TelemetrySessionState>.broadcast();
  TelemetrySessionState _currentState = TelemetrySessionState.initial();

  TelemetrySessionManager({
    WifiScannerService? scannerService,
    LocalDbHelper? dbHelper,
    SyncService? syncService,
  })  : _scannerService = scannerService ?? WifiScannerService(),
        _dbHelper = dbHelper ?? LocalDbHelper.instance,
        _syncService = syncService ?? SyncService.instance;

  /// Stream of session state updates for UI binding.
  Stream<TelemetrySessionState> get sessionStream => _stateController.stream;

  /// Current state snapshot.
  TelemetrySessionState get currentState => _currentState;

  void _emit(TelemetrySessionState next) {
    _currentState = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  /// Begins a time-boxed telemetry scan session for the selected [room].
  Future<bool> startSession({
    Duration duration = defaultSessionDuration,
    Duration sampleInterval = defaultSampleInterval,
    CampusRoom? room,
    double? latitude,
    double? longitude,
    String? userId,
  }) async {
    if (_currentState.isActive) {
      debugPrint('TelemetrySessionManager: session is already running');
      return false;
    }

    final targetRoom = room ?? CampusLayoutCatalog.defaultRoom;
    final xCoord = longitude ?? targetRoom.centerX;
    final yCoord = latitude ?? targetRoom.centerY;
    final resolvedUserId = userId ?? AuthService.instance.userId;

    final hasPerms = await _scannerService.hasPermissions();
    if (!hasPerms) {
      final granted = await _scannerService.requestPermissions();
      if (!granted) {
        _emit(
          _currentState.copyWith(
            isActive: false,
            errorMessage:
                'Location & Wi-Fi permissions are required by Android to read BSSID and RSSI.',
          ),
        );
        return false;
      }
    }

    final sessionId = _uuid.v4();
    final connectedInfo = await _scannerService.getCurrentWifiInfo();

    _emit(
      TelemetrySessionState(
        isActive: true,
        elapsed: Duration.zero,
        remaining: duration,
        connectedSsid: connectedInfo?.ssid,
        connectedBssid: connectedInfo?.bssid,
        connectedRssi: connectedInfo?.rssi,
        totalSamplesCollected: 0,
        latestScanResults: _currentState.latestScanResults,
        sessionId: sessionId,
        targetRoom: targetRoom.name,
        targetFloor: targetRoom.floor,
        statusMessage:
            'Scanning nearby APs in ${targetRoom.name} (${targetRoom.floor})...',
        errorMessage: null,
      ),
    );

    // Initial scan sample
    await _executeSample(
      room: targetRoom,
      x: xCoord,
      y: yCoord,
      sessionId: sessionId,
      userId: resolvedUserId,
    );

    // Ticking timer for UI progress (every 1 second)
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final newElapsed = _currentState.elapsed + const Duration(seconds: 1);
      final newRemaining = duration - newElapsed;

      if (newRemaining <= Duration.zero) {
        stopSession();
      } else {
        _emit(
          _currentState.copyWith(
            elapsed: newElapsed,
            remaining: newRemaining,
          ),
        );
      }
    });

    // Periodic scanning timer
    _sessionTimer = Timer.periodic(sampleInterval, (timer) async {
      if (!_currentState.isActive) {
        timer.cancel();
        return;
      }
      await _executeSample(
        room: targetRoom,
        x: xCoord,
        y: yCoord,
        sessionId: sessionId,
        userId: resolvedUserId,
      );
    });

    return true;
  }

  /// Executes a single immediate scan for [room] without running a 30s timer.
  Future<List<WifiScanResult>> performQuickScan({
    CampusRoom? room,
    String? userId,
  }) async {
    final targetRoom = room ?? CampusLayoutCatalog.defaultRoom;
    final resolvedUserId = userId ?? AuthService.instance.userId;

    final hasPerms = await _scannerService.hasPermissions();
    if (!hasPerms) {
      final granted = await _scannerService.requestPermissions();
      if (!granted) {
        _emit(
          _currentState.copyWith(
            errorMessage:
                'Location & Wi-Fi permissions are required to scan nearby APs.',
          ),
        );
        return [];
      }
    }

    await _executeSample(
      room: targetRoom,
      x: targetRoom.centerX,
      y: targetRoom.centerY,
      sessionId: 'quick-${_uuid.v4().substring(0, 8)}',
      userId: resolvedUserId,
    );

    _syncService.syncNow();
    return _currentState.latestScanResults;
  }

  /// Executes a single scan cycle, writes records to SQLite, and updates state.
  Future<void> _executeSample({
    required CampusRoom room,
    required double x,
    required double y,
    required String sessionId,
    required String userId,
  }) async {
    if (_isSampling) return;
    _isSampling = true;

    try {
      final now = DateTime.now();
      final nearbyAps = await _scannerService.getNearbyWifiAccessPoints();
      final connectedInfo = await _scannerService.getCurrentWifiInfo();

      // Sort strongest RSSI (closest to 0 dBm) first for easy BSSID identification
      final sortedAps = List<WifiScanResult>.from(nearbyAps)
        ..sort((a, b) => b.rssi.compareTo(a.rssi));

      final List<WifiScanRecord> recordsToCache = sortedAps.map((ap) {
        return WifiScanRecord(
          bssid: ap.bssid,
          ssid: ap.ssid,
          rssi: ap.rssi,
          frequency: ap.frequency,
          timestamp: now,
          campus: room.campus,
          floor: room.floor,
          room: room.name,
          floorPlanId: room.floorPlanId,
          x: x,
          y: y,
          latitude: y,
          longitude: x,
          sessionId: sessionId,
          userId: userId,
          isSynced: false,
        );
      }).toList();

      if (recordsToCache.isNotEmpty) {
        await _dbHelper.insertBatch(recordsToCache);
      }

      final warning = sortedAps.isEmpty
          ? 'No Wi-Fi APs returned. Ensure Wi-Fi and Device Location (GPS) are enabled on a physical Android device.'
          : null;

      _emit(
        _currentState.copyWith(
          connectedSsid: connectedInfo?.ssid ?? _currentState.connectedSsid,
          connectedBssid: connectedInfo?.bssid ?? _currentState.connectedBssid,
          connectedRssi: connectedInfo?.rssi ?? _currentState.connectedRssi,
          totalSamplesCollected:
              _currentState.totalSamplesCollected + recordsToCache.length,
          latestScanResults: sortedAps,
          targetRoom: room.name,
          targetFloor: room.floor,
          statusMessage: sortedAps.isNotEmpty
              ? 'Captured ${sortedAps.length} APs in ${room.name} (strongest: ${sortedAps.first.rssi} dBm)'
              : 'Scan completed with 0 APs detected.',
          errorMessage: warning,
          clearError: warning == null,
        ),
      );
    } catch (e) {
      debugPrint('TelemetrySessionManager: scan sample failed – $e');
      _emit(
        _currentState.copyWith(
          errorMessage: 'Wi-Fi scan error: $e',
        ),
      );
    } finally {
      _isSampling = false;
    }
  }

  /// Stops the current telemetry session and requests an immediate sync.
  void stopSession() {
    if (!_currentState.isActive) return;

    _tickTimer?.cancel();
    _tickTimer = null;
    _sessionTimer?.cancel();
    _sessionTimer = null;

    _emit(
      _currentState.copyWith(
        isActive: false,
        remaining: Duration.zero,
        statusMessage:
            'Session finished (${_currentState.totalSamplesCollected} samples cached locally). Syncing...',
      ),
    );

    debugPrint('TelemetrySessionManager: session ended; triggering sync');

    // Attempt to upload any collected samples if internet is present
    _syncService.syncNow();
  }

  /// Dispose resources.
  void dispose() {
    stopSession();
    _stateController.close();
  }
}
