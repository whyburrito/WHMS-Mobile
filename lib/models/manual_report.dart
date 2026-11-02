/// Data model representing a manual community signal quality report.
///
/// Corresponds to SRS §3.1.2 and §3.3.1 (Manual Reporting Page):
/// Features location selection (campus, floor, room), subjective signal
/// quality rating ('strong', 'moderate', 'weak', 'dead_zone'), optional notes,
/// timestamp, and an [isSynced] flag for offline-first caching.
class ManualReport {
  final int? id;
  final String campus;
  final String floor;
  final String room;
  final String signalQuality; // 'strong', 'moderate', 'weak', 'dead_zone'
  final String? notes;
  final DateTime timestamp;
  final bool isSynced;

  ManualReport({
    this.id,
    required this.campus,
    required this.floor,
    required this.room,
    required this.signalQuality,
    this.notes,
    required this.timestamp,
    this.isSynced = false,
  });

  /// Deserialize from SQLite row map.
  factory ManualReport.fromMap(Map<String, dynamic> map) {
    return ManualReport(
      id: map['id'] as int?,
      campus: map['campus'] as String,
      floor: map['floor'] as String,
      room: map['room'] as String,
      signalQuality: map['signal_quality'] as String,
      notes: map['notes'] as String?,
      timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
      isSynced: (map['is_synced'] as int) == 1,
    );
  }

  /// Serialize to SQLite row map.
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'campus': campus,
      'floor': floor,
      'room': room,
      'signal_quality': signalQuality,
      'notes': notes,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'is_synced': isSynced ? 1 : 0,
    };
  }

  /// Serialize to Firestore document map (excludes local database primary key).
  Map<String, dynamic> toFirestoreMap() {
    return {
      'campus': campus,
      'floor': floor,
      'room': room,
      'signal_quality': signalQuality,
      'notes': notes ?? '',
      'timestamp': timestamp.toIso8601String(),
    };
  }

  /// Create a copy with modified fields.
  ManualReport copyWith({
    int? id,
    String? campus,
    String? floor,
    String? room,
    String? signalQuality,
    String? notes,
    DateTime? timestamp,
    bool? isSynced,
  }) {
    return ManualReport(
      id: id ?? this.id,
      campus: campus ?? this.campus,
      floor: floor ?? this.floor,
      room: room ?? this.room,
      signalQuality: signalQuality ?? this.signalQuality,
      notes: notes ?? this.notes,
      timestamp: timestamp ?? this.timestamp,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  @override
  String toString() {
    return 'ManualReport(id: $id, $campus / $floor / $room: $signalQuality, '
        'notes: "$notes", timestamp: $timestamp, synced: $isSynced)';
  }
}
