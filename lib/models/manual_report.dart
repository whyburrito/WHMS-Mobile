import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

/// Data model representing a manual community signal quality report.
///
/// Corresponds to SRS §3.1.2 and §3.3.1 (Manual Reporting Page):
/// Features location selection (campus, floor, room), subjective signal
/// quality rating ('strong', 'moderate', 'weak', 'dead_zone'), optional notes,
/// floor plan coordinates `(x, y)`, timestamp, and an [isSynced] flag.
class ManualReport {
  static const Uuid _uuid = Uuid();

  final int? id;
  final String recordId;
  final String campus;
  final String floor;
  final String room;
  final String floorPlanId;
  final double x;
  final double y;
  final String signalQuality; // 'strong', 'moderate', 'weak', 'dead_zone'
  final String? notes;
  final DateTime timestamp;
  final String userId;
  final bool isSynced;

  ManualReport({
    this.id,
    String? recordId,
    required this.campus,
    required this.floor,
    required this.room,
    this.floorPlanId = 'campus-building-fl5',
    this.x = 190.0,
    this.y = 150.0,
    required this.signalQuality,
    this.notes,
    required this.timestamp,
    this.userId = 'anonymous',
    this.isSynced = false,
  }) : recordId = recordId ?? _uuid.v4();

  /// Deserialize from SQLite row map.
  factory ManualReport.fromMap(Map<String, dynamic> map) {
    return ManualReport(
      id: map['id'] as int?,
      recordId: (map['record_id'] as String?) ?? _uuid.v4(),
      campus: (map['campus'] as String?) ?? 'CIIT Main Campus',
      floor: (map['floor'] as String?) ?? '5th Floor',
      room: (map['room'] as String?) ?? 'Room 501',
      floorPlanId: (map['floor_plan_id'] as String?) ?? 'campus-building-fl5',
      x: (map['x'] as num?)?.toDouble() ?? 190.0,
      y: (map['y'] as num?)?.toDouble() ?? 150.0,
      signalQuality: (map['signal_quality'] as String?) ?? 'moderate',
      notes: map['notes'] as String?,
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (map['timestamp'] as num).toInt(),
      ),
      userId: (map['user_id'] as String?) ?? 'anonymous',
      isSynced: ((map['is_synced'] as num?)?.toInt() ?? 0) == 1,
    );
  }

  /// Deserialize from Firestore document map.
  factory ManualReport.fromFirestore(
    Map<String, dynamic> data, {
    String? docId,
  }) {
    DateTime parsedTime = DateTime.now();
    final rawTs = data['timestamp'];
    if (rawTs is Timestamp) {
      parsedTime = rawTs.toDate();
    } else if (rawTs is String) {
      parsedTime = DateTime.tryParse(rawTs) ?? DateTime.now();
    } else if (rawTs is int) {
      parsedTime = DateTime.fromMillisecondsSinceEpoch(rawTs);
    }

    return ManualReport(
      recordId: docId ?? (data['recordId'] as String?) ?? _uuid.v4(),
      campus: (data['campus'] as String?) ?? 'CIIT Main Campus',
      floor: (data['floor'] as String?) ?? '5th Floor',
      room: (data['room'] as String?) ?? 'Room 501',
      floorPlanId: (data['floorPlanId'] as String?) ?? 'campus-building-fl5',
      x: (data['x'] as num?)?.toDouble() ?? 190.0,
      y: (data['y'] as num?)?.toDouble() ?? 150.0,
      signalQuality: (data['signal_quality'] as String?) ??
          (data['signalQuality'] as String?) ??
          'moderate',
      notes: data['notes'] as String?,
      timestamp: parsedTime,
      userId: (data['userId'] as String?) ?? 'anonymous',
      isSynced: true,
    );
  }

  /// Serialize to SQLite row map.
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'record_id': recordId,
      'campus': campus,
      'floor': floor,
      'room': room,
      'floor_plan_id': floorPlanId,
      'x': x,
      'y': y,
      'signal_quality': signalQuality,
      'notes': notes,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'user_id': userId,
      'is_synced': isSynced ? 1 : 0,
    };
  }

  /// Serialize to Firestore document map.
  Map<String, dynamic> toFirestoreMap() {
    return {
      'recordId': recordId,
      'campus': campus,
      'floor': floor,
      'room': room,
      'floorPlanId': floorPlanId,
      'x': x,
      'y': y,
      'signal_quality': signalQuality,
      'signalQuality': signalQuality,
      'notes': notes ?? '',
      'timestamp': Timestamp.fromDate(timestamp),
      'timestampIso': timestamp.toIso8601String(),
      'userId': userId,
    };
  }

  /// Create a copy with modified fields.
  ManualReport copyWith({
    int? id,
    String? recordId,
    String? campus,
    String? floor,
    String? room,
    String? floorPlanId,
    double? x,
    double? y,
    String? signalQuality,
    String? notes,
    DateTime? timestamp,
    String? userId,
    bool? isSynced,
  }) {
    return ManualReport(
      id: id ?? this.id,
      recordId: recordId ?? this.recordId,
      campus: campus ?? this.campus,
      floor: floor ?? this.floor,
      room: room ?? this.room,
      floorPlanId: floorPlanId ?? this.floorPlanId,
      x: x ?? this.x,
      y: y ?? this.y,
      signalQuality: signalQuality ?? this.signalQuality,
      notes: notes ?? this.notes,
      timestamp: timestamp ?? this.timestamp,
      userId: userId ?? this.userId,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  @override
  String toString() {
    return 'ManualReport(id: $id, $campus / $floor / $room: $signalQuality, '
        'notes: "$notes", timestamp: $timestamp, synced: $isSynced)';
  }
}
