/// Data model representing a single Wi-Fi telemetry scan record.
///
/// Each record captures the BSSID (access point MAC address), the raw RSSI
/// signal strength, a timestamp, and geographic coordinates at the moment
/// of capture. The [isSynced] flag tracks whether the record has been
/// uploaded to Firebase Firestore.
class WifiScanRecord {
  final int? id;
  final String bssid;
  final int rssi;
  final DateTime timestamp;
  final double latitude;
  final double longitude;
  final bool isSynced;

  WifiScanRecord({
    this.id,
    required this.bssid,
    required this.rssi,
    required this.timestamp,
    required this.latitude,
    required this.longitude,
    this.isSynced = false,
  });

  /// Deserialize from a SQLite row map.
  factory WifiScanRecord.fromMap(Map<String, dynamic> map) {
    return WifiScanRecord(
      id: map['id'] as int?,
      bssid: map['bssid'] as String,
      rssi: map['rssi'] as int,
      timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
      latitude: map['latitude'] as double,
      longitude: map['longitude'] as double,
      isSynced: (map['is_synced'] as int) == 1,
    );
  }

  /// Serialize to a SQLite-compatible map.
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'bssid': bssid,
      'rssi': rssi,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'latitude': latitude,
      'longitude': longitude,
      'is_synced': isSynced ? 1 : 0,
    };
  }

  /// Serialize to a Firestore-compatible map (excludes local-only fields).
  Map<String, dynamic> toFirestoreMap() {
    return {
      'bssid': bssid,
      'rssi': rssi,
      'timestamp': timestamp.toIso8601String(),
      'latitude': latitude,
      'longitude': longitude,
    };
  }

  /// Create a copy with updated fields.
  WifiScanRecord copyWith({
    int? id,
    String? bssid,
    int? rssi,
    DateTime? timestamp,
    double? latitude,
    double? longitude,
    bool? isSynced,
  }) {
    return WifiScanRecord(
      id: id ?? this.id,
      bssid: bssid ?? this.bssid,
      rssi: rssi ?? this.rssi,
      timestamp: timestamp ?? this.timestamp,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  @override
  String toString() {
    return 'WifiScanRecord(id: $id, bssid: $bssid, rssi: $rssi, '
        'timestamp: $timestamp, lat: $latitude, lng: $longitude, '
        'synced: $isSynced)';
  }
}
