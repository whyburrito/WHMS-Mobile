import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

/// Result of a native Wi-Fi scan via the Android WifiManager API.
class WifiScanResult {
  /// The BSSID (MAC address) of the access point.
  final String bssid;

  /// The raw RSSI value in dBm (e.g. -50 dBm).
  final int rssi;

  /// The SSID (human-readable network name), if available.
  final String ssid;

  /// The frequency in MHz (e.g. 2412 for 2.4GHz, 5180 for 5GHz).
  final int frequency;

  /// The physical Wi-Fi link speed in Mbps (from `WifiInfo.getLinkSpeed()`), if connected.
  final int? linkSpeedMbps;

  WifiScanResult({
    required this.bssid,
    required this.rssi,
    required this.ssid,
    this.frequency = 0,
    this.linkSpeedMbps,
  });

  factory WifiScanResult.fromMap(Map<String, dynamic> map) {
    return WifiScanResult(
      bssid: map['bssid'] as String,
      rssi: (map['rssi'] as num).toInt(),
      ssid: map['ssid'] as String? ?? '<hidden>',
      frequency: (map['frequency'] as num?)?.toInt() ?? 0,
      linkSpeedMbps: (map['linkSpeedMbps'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'bssid': bssid,
      'rssi': rssi,
      'ssid': ssid,
      'frequency': frequency,
      if (linkSpeedMbps != null) 'linkSpeedMbps': linkSpeedMbps,
    };
  }

  @override
  String toString() =>
      'WifiScanResult(bssid: $bssid, rssi: $rssi dBm, ssid: $ssid, freq: ${frequency}MHz, link: ${linkSpeedMbps ?? "-"}Mbps)';
}

/// Service that communicates with the native Android layer via a
/// [MethodChannel] to extract Wi-Fi telemetry from the WifiManager API.
///
/// This is invoked on user initiation only — strictly obeying battery
/// optimization and privacy guidelines (SRS §3.1.1, §3.2.2).
class WifiScannerService {
  static const MethodChannel _channel =
      MethodChannel('com.whms.whms_mobile/wifi');

  /// Request the current connected Wi-Fi info (BSSID + RSSI + Link Speed) from
  /// the native Android WifiManager.
  Future<WifiScanResult?> getCurrentWifiInfo() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getCurrentWifiInfo',
      );

      if (result == null) {
        debugPrint('WifiScannerService: no connected Wi-Fi info returned');
        return null;
      }

      return WifiScanResult.fromMap(result);
    } on PlatformException catch (e) {
      debugPrint('WifiScannerService: platform error – ${e.message}');
      rethrow;
    }
  }

  /// Scans the environment to extract the RSSI and BSSID of all nearby
  /// access points (per SRS §3.1.1).
  Future<List<WifiScanResult>> getNearbyWifiAccessPoints() async {
    try {
      final results = await _channel.invokeListMethod<dynamic>(
        'getNearbyWifiAccessPoints',
      );

      if (results == null || results.isEmpty) {
        debugPrint('WifiScannerService: no nearby access points detected');
        return [];
      }

      return results
          .whereType<Map<Object?, Object?>>()
          .map(
            (item) => WifiScanResult.fromMap(Map<String, dynamic>.from(item)),
          )
          .toList();
    } on PlatformException catch (e) {
      debugPrint('WifiScannerService: nearby AP scan failed – ${e.message}');
      rethrow;
    }
  }

  /// Check whether the app has the necessary runtime permissions to
  /// read Wi-Fi state and scan APs (ACCESS_FINE_LOCATION on Android 8.0+).
  Future<bool> hasPermissions() async {
    try {
      final granted = await _channel.invokeMethod<bool>('checkPermissions');
      return granted ?? false;
    } on PlatformException catch (e) {
      debugPrint('WifiScannerService: permission check failed – ${e.message}');
      return false;
    }
  }

  /// Request the necessary runtime permissions from the user.
  /// Returns `true` if all required permissions were granted.
  Future<bool> requestPermissions() async {
    try {
      final granted = await _channel.invokeMethod<bool>('requestPermissions');
      return granted ?? false;
    } on PlatformException catch (e) {
      debugPrint(
        'WifiScannerService: permission request failed – ${e.message}',
      );
      return false;
    }
  }
}
