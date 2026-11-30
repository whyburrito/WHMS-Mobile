import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

/// Data model representing a single Wi-Fi telemetry and throughput scan record.
///
/// Captures the BSSID (access point MAC address), SSID, raw RSSI signal
/// strength (`dBm`), frequency (`MHz`), physical Wi-Fi link speed (`Mbps`),
/// active internet download speed (`Mbps`), round-trip ping latency (`ms`),
/// timestamp, room metadata, and floor plan coordinates `(x, y)`.
/// The [recordId] UUID ensures idempotent Firestore batch uploads without
/// duplicates (SRS US11).
class WifiScanRecord {
  static const Uuid _uuid = Uuid();

  final int? id;
  final String recordId;
  final String bssid;
  final String ssid;
  final int rssi;
  final int frequency;
  final int? linkSpeedMbps;
  final double? downloadMbps;
  final int? latencyMs;
  final DateTime timestamp;
  final String campus;
  final String floor;
  final String room;
  final String floorPlanId;
  final double x;
  final double y;
  final double latitude;
  final double longitude;
  final String sessionId;
  final String userId;
  final String locationSource;
  final bool isSynced;

  WifiScanRecord({
    this.id,
    String? recordId,
    required this.bssid,
    this.ssid = '<hidden>',
    required this.rssi,
    this.frequency = 0,
    this.linkSpeedMbps,
    this.downloadMbps,
    this.latencyMs,
    required this.timestamp,
    this.campus = 'CIIT Interweave',
    this.floor = '5th Floor',
    this.room = 'Room 501',
    this.floorPlanId = 'campus-building-fl5',
    double? x,
    double? y,
    this.latitude = 0.0,
    this.longitude = 0.0,
    this.sessionId = 'manual-scan',
    this.userId = 'anonymous',
    this.locationSource = 'manual',
    this.isSynced = false,
  })  : recordId = recordId ?? _uuid.v4(),
        x = x ?? longitude,
        y = y ?? latitude;

  /// Deserialize from a SQLite row map.
  factory WifiScanRecord.fromMap(Map<String, dynamic> map) {
    final lat = (map['latitude'] as num?)?.toDouble() ?? 0.0;
    final lng = (map['longitude'] as num?)?.toDouble() ?? 0.0;
    final xVal = (map['x'] as num?)?.toDouble() ?? lng;
    final yVal = (map['y'] as num?)?.toDouble() ?? lat;

    return WifiScanRecord(
      id: map['id'] as int?,
      recordId: (map['record_id'] as String?) ?? _uuid.v4(),
      bssid: map['bssid'] as String,
      ssid: (map['ssid'] as String?) ?? '<hidden>',
      rssi: (map['rssi'] as num).toInt(),
      frequency: (map['frequency'] as num?)?.toInt() ?? 0,
      linkSpeedMbps: (map['link_speed_mbps'] as num?)?.toInt(),
      downloadMbps: (map['download_mbps'] as num?)?.toDouble(),
      latencyMs: (map['latency_ms'] as num?)?.toInt(),
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (map['timestamp'] as num).toInt(),
      ),
      campus: (map['campus'] as String?) ?? 'CIIT Interweave',
      floor: (map['floor'] as String?) ?? '5th Floor',
      room: (map['room'] as String?) ?? 'Room 501',
      floorPlanId: (map['floor_plan_id'] as String?) ?? 'campus-building-fl5',
      x: xVal,
      y: yVal,
      latitude: lat,
      longitude: lng,
      sessionId: (map['session_id'] as String?) ?? 'session',
      userId: (map['user_id'] as String?) ?? 'anonymous',
      locationSource: (map['location_source'] as String?) ?? 'manual',
      isSynced: ((map['is_synced'] as num?)?.toInt() ?? 0) == 1,
    );
  }

  /// Deserialize from a Firestore document map.
  factory WifiScanRecord.fromFirestore(
    Map<String, dynamic> data, {
    String? docId,
  }) {
    DateTime parsedTime = DateTime.now();
    final rawTs = data['timestamp'] ?? data['timestampIso'];
    if (rawTs is Timestamp) {
      parsedTime = rawTs.toDate();
    } else if (rawTs is String) {
      parsedTime = DateTime.tryParse(rawTs) ?? DateTime.now();
    } else if (rawTs is int) {
      parsedTime = DateTime.fromMillisecondsSinceEpoch(rawTs);
    }

    final xVal =
        (data['x'] as num?)?.toDouble() ??
        (data['longitude'] as num?)?.toDouble() ??
        190.0;
    final yVal =
        (data['y'] as num?)?.toDouble() ??
        (data['latitude'] as num?)?.toDouble() ??
        150.0;

    return WifiScanRecord(
      recordId: docId ?? (data['recordId'] as String?) ?? _uuid.v4(),
      bssid: (data['bssid'] as String?) ?? '00:00:00:00:00:00',
      ssid: (data['ssid'] as String?) ?? '<hidden>',
      rssi: (data['rssi'] as num?)?.toInt() ?? -75,
      frequency: (data['frequency'] as num?)?.toInt() ?? 0,
      linkSpeedMbps: (data['linkSpeedMbps'] as num?)?.toInt(),
      downloadMbps: (data['downloadMbps'] as num?)?.toDouble(),
      latencyMs: (data['latencyMs'] as num?)?.toInt(),
      timestamp: parsedTime,
      campus: (data['campus'] as String?) ?? 'CIIT Interweave',
      floor: (data['floor'] as String?) ?? '',
      room: (data['room'] as String?) ?? '',
      floorPlanId: (data['floorPlanId'] as String?) ?? '',
      x: xVal,
      y: yVal,
      latitude: yVal,
      longitude: xVal,
      sessionId: (data['sessionId'] as String?) ?? 'cloud',
      userId: (data['userId'] as String?) ?? 'anonymous',
      locationSource:
          (data['locationSource'] as String?) ??
          (data['location_source'] as String?) ??
          'manual',
      isSynced: true,
    );
  }

  /// Serialize to a SQLite-compatible map.
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'record_id': recordId,
      'bssid': bssid,
      'ssid': ssid,
      'rssi': rssi,
      'frequency': frequency,
      'link_speed_mbps': linkSpeedMbps,
      'download_mbps': downloadMbps,
      'latency_ms': latencyMs,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'campus': campus,
      'floor': floor,
      'room': room,
      'floor_plan_id': floorPlanId,
      'x': x,
      'y': y,
      'latitude': latitude != 0.0 ? latitude : y,
      'longitude': longitude != 0.0 ? longitude : x,
      'session_id': sessionId,
      'user_id': userId,
      'location_source': locationSource,
      'is_synced': isSynced ? 1 : 0,
    };
  }

  /// Serialize to a Firestore-compatible map aligned with `whms-web`'s
  /// `useTelemetryData.js` hook and `PB15` contract.
  Map<String, dynamic> toFirestoreMap() {
    return {
      'recordId': recordId,
      'bssid': bssid,
      'ssid': ssid,
      'rssi': rssi,
      'frequency': frequency,
      'linkSpeedMbps': linkSpeedMbps,
      'downloadMbps': downloadMbps,
      'latencyMs': latencyMs,
      'timestamp': Timestamp.fromDate(timestamp),
      'timestampIso': timestamp.toIso8601String(),
      'campus': campus,
      'floor': floor,
      'room': room,
      'floorPlanId': floorPlanId,
      'x': x,
      'y': y,
      'latitude': latitude != 0.0 ? latitude : y,
      'longitude': longitude != 0.0 ? longitude : x,
      'sessionId': sessionId,
      'userId': userId,
      'locationSource': locationSource,
    };
  }

  /// Create a copy with updated fields.
  WifiScanRecord copyWith({
    int? id,
    String? recordId,
    String? bssid,
    String? ssid,
    int? rssi,
    int? frequency,
    int? linkSpeedMbps,
    double? downloadMbps,
    int? latencyMs,
    DateTime? timestamp,
    String? campus,
    String? floor,
    String? room,
    String? floorPlanId,
    double? x,
    double? y,
    double? latitude,
    double? longitude,
    String? sessionId,
    String? userId,
    String? locationSource,
    bool? isSynced,
  }) {
    return WifiScanRecord(
      id: id ?? this.id,
      recordId: recordId ?? this.recordId,
      bssid: bssid ?? this.bssid,
      ssid: ssid ?? this.ssid,
      rssi: rssi ?? this.rssi,
      frequency: frequency ?? this.frequency,
      linkSpeedMbps: linkSpeedMbps ?? this.linkSpeedMbps,
      downloadMbps: downloadMbps ?? this.downloadMbps,
      latencyMs: latencyMs ?? this.latencyMs,
      timestamp: timestamp ?? this.timestamp,
      campus: campus ?? this.campus,
      floor: floor ?? this.floor,
      room: room ?? this.room,
      floorPlanId: floorPlanId ?? this.floorPlanId,
      x: x ?? this.x,
      y: y ?? this.y,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      sessionId: sessionId ?? this.sessionId,
      userId: userId ?? this.userId,
      locationSource: locationSource ?? this.locationSource,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  @override
  String toString() {
    return 'WifiScanRecord(id: $id, room: $room, bssid: $bssid, ssid: $ssid, '
        'rssi: $rssi dBm, dl: ${downloadMbps ?? "-"} Mbps, '
        'ping: ${latencyMs ?? "-"} ms, synced: $isSynced)';
  }
}
