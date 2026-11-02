import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/wifi_scan_record.dart';
import 'local_db_helper.dart';
import 'wifi_scanner_service.dart';
import 'sync_service.dart';

/// State snapshot of an ongoing telemetry collection session.
///
/// Corresponds to SRS §3.1.1 and §3.3.1 (Telemetry Session Page):
/// Tracks elapsed time, remaining time, current connected SSID,
/// and total samples collected during the session.
class TelemetrySessionState {
  final bool isActive;
  final Duration elapsed;
  final Duration remaining;
  final String? connectedSsid;
  final int totalSamplesCollected;
  final List<WifiScanResult> latestScanResults;

  const TelemetrySessionState({
    required this.isActive,
    required this.elapsed,
    required this.remaining,
    this.connectedSsid,
    required this.totalSamplesCollected,
    required this.latestScanResults,
  });

  factory TelemetrySessionState.initial() {
    return const TelemetrySessionState(
      isActive: false,
      elapsed: Duration.zero,
      remaining: Duration.zero,
      connectedSsid: null,
      totalSamplesCollected: 0,
      latestScanResults: [],
    );
  }

  TelemetrySessionState copyWith({
    bool? isActive,
    Duration? elapsed,
    Duration? remaining,
    String? connectedSsid,
    int? totalSamplesCollected,
    List<WifiScanResult>? latestScanResults,
  }) {
    return TelemetrySessionState(
      isActive: isActive ?? this.isActive,
      elapsed: elapsed ?? this.elapsed,
      remaining: remaining ?? this.remaining,
      connectedSsid: connectedSsid ?? this.connectedSsid,
      totalSamplesCollected:
          totalSamplesCollected ?? this.totalSamplesCollected,
      latestScanResults: latestScanResults ?? this.latestScanResults,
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
        _syncService = syncService ?? SyncService();

  /// Stream of session state updates for UI binding.
  Stream<TelemetrySessionState> get sessionStream => _stateController.stream;

  /// Current state snapshot.
  TelemetrySessionState get currentState => _currentState;

  /// Begins a time-boxed telemetry scan session.
  ///
  /// [duration]: Total session duration (defaults to 30 seconds per SRS §3.1.1).
  /// [sampleInterval]: Frequency between Wi-Fi scans (default: 5 seconds).
  /// [latitude] / [longitude]: User's current location or map anchor.
  Future<bool> startSession({
    Duration duration = defaultSessionDuration,
    Duration sampleInterval = defaultSampleInterval,
    double latitude = 0.0,
    double longitude = 0.0,
  }) async {
    if (_currentState.isActive) {
      debugPrint('TelemetrySessionManager: session is already running');
      return false;
    }

    final hasPerms = await _scannerService.hasPermissions();
    if (!hasPerms) {
      final granted = await _scannerService.requestPermissions();
      if (!granted) {
        debugPrint('TelemetrySessionManager: required permissions denied');
        return false;
      }
    }

    final connectedInfo = await _scannerService.getCurrentWifiInfo();

    _currentState = TelemetrySessionState(
      isActive: true,
      elapsed: Duration.zero,
      remaining: duration,
      connectedSsid: connectedInfo?.ssid,
      totalSamplesCollected: 0,
      latestScanResults: [],
    );
    _stateController.add(_currentState);

    // Initial scan sample
    await _executeSample(latitude: latitude, longitude: longitude);

    // Ticking timer for UI progress (every 1 second)
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final newElapsed = _currentState.elapsed + const Duration(seconds: 1);
      final newRemaining = duration - newElapsed;

      if (newRemaining <= Duration.zero) {
        stopSession();
      } else {
        _currentState = _currentState.copyWith(
          elapsed: newElapsed,
          remaining: newRemaining,
        );
        _stateController.add(_currentState);
      }
    });

    // Periodic scanning timer
    _sessionTimer = Timer.periodic(sampleInterval, (timer) async {
      if (!_currentState.isActive) {
        timer.cancel();
        return;
      }
      await _executeSample(latitude: latitude, longitude: longitude);
    });

    return true;
  }

  /// Executes a single scan cycle, writes records to SQLite, and updates state.
  Future<void> _executeSample({
    required double latitude,
    required double longitude,
  }) async {
    if (_isSampling) return;
    _isSampling = true;

    try {
      final now = DateTime.now();
      final nearbyAps = await _scannerService.getNearbyWifiAccessPoints();
      final connectedInfo = await _scannerService.getCurrentWifiInfo();

      final List<WifiScanRecord> recordsToCache = nearbyAps.map((ap) {
        return WifiScanRecord(
          bssid: ap.bssid,
          rssi: ap.rssi,
          timestamp: now,
          latitude: latitude,
          longitude: longitude,
          isSynced: false,
        );
      }).toList();

      if (recordsToCache.isNotEmpty) {
        await _dbHelper.insertBatch(recordsToCache);
      }

      _currentState = _currentState.copyWith(
        connectedSsid: connectedInfo?.ssid ?? _currentState.connectedSsid,
        totalSamplesCollected:
            _currentState.totalSamplesCollected + recordsToCache.length,
        latestScanResults: nearbyAps,
      );
      _stateController.add(_currentState);

      debugPrint(
        'TelemetrySessionManager: sampled ${recordsToCache.length} APs at $now',
      );
    } catch (e) {
      debugPrint('TelemetrySessionManager: scan sample failed – $e');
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

    _currentState = _currentState.copyWith(
      isActive: false,
      remaining: Duration.zero,
    );
    _stateController.add(_currentState);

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
