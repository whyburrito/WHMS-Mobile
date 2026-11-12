import 'package:flutter/material.dart';

/// Map layer visualization mode (`PB07` & `PB15`).
enum HeatMapMetricMode {
  signalDbm,
  speedMbps,
}

/// Signal quality classification aligned with WHMS SRS §3.1.4 & §3.3.1.
enum SignalCondition {
  strong,
  moderate,
  weak,
  deadZone,
  noData;

  /// Classify raw RSSI (dBm) into a discrete signal condition.
  static SignalCondition fromRssi(double? rssi) {
    if (rssi == null || rssi.isNaN) return SignalCondition.noData;
    if (rssi >= -55) return SignalCondition.strong;
    if (rssi >= -70) return SignalCondition.moderate;
    if (rssi >= -85) return SignalCondition.weak;
    return SignalCondition.deadZone;
  }

  /// Parse a subjective manual report string into a [SignalCondition].
  static SignalCondition fromQualityString(String? quality) {
    switch (quality?.toLowerCase().trim()) {
      case 'strong':
        return SignalCondition.strong;
      case 'moderate':
        return SignalCondition.moderate;
      case 'weak':
        return SignalCondition.weak;
      case 'dead_zone':
      case 'deadzone':
      case 'disconnected':
        return SignalCondition.deadZone;
      default:
        return SignalCondition.noData;
    }
  }

  /// Database/Firestore wire value for manual reports.
  String get wireValue {
    switch (this) {
      case SignalCondition.strong:
        return 'strong';
      case SignalCondition.moderate:
        return 'moderate';
      case SignalCondition.weak:
        return 'weak';
      case SignalCondition.deadZone:
        return 'dead_zone';
      case SignalCondition.noData:
        return 'no_data';
    }
  }

  String get label {
    switch (this) {
      case SignalCondition.strong:
        return 'Strong';
      case SignalCondition.moderate:
        return 'Moderate';
      case SignalCondition.weak:
        return 'Weak';
      case SignalCondition.deadZone:
        return 'Dead Zone';
      case SignalCondition.noData:
        return 'No Data';
    }
  }

  String get thresholdLabel {
    switch (this) {
      case SignalCondition.strong:
        return '≥ -55 dBm';
      case SignalCondition.moderate:
        return '-70 to -56 dBm';
      case SignalCondition.weak:
        return '-85 to -71 dBm';
      case SignalCondition.deadZone:
        return '< -85 dBm';
      case SignalCondition.noData:
        return 'Unmeasured';
    }
  }

  Color get color {
    switch (this) {
      case SignalCondition.strong:
        return const Color(0xFF22C55E); // Green
      case SignalCondition.moderate:
        return const Color(0xFFEAB308); // Yellow/Amber
      case SignalCondition.weak:
        return const Color(0xFFF97316); // Orange
      case SignalCondition.deadZone:
        return const Color(0xFFEF4444); // Red
      case SignalCondition.noData:
        return const Color(0xFF94A3B8); // Slate grey
    }
  }
}

/// Internet download throughput classification (`PB15`) aligned with `whms-web`.
enum SpeedCondition {
  fast,
  moderate,
  slow,
  noThroughput,
  noData;

  /// Classify measured download speed (`Mbps`) into a discrete speed condition.
  static SpeedCondition fromMbps(double? mbps) {
    if (mbps == null || mbps.isNaN) return SpeedCondition.noData;
    if (mbps >= 25.0) return SpeedCondition.fast;
    if (mbps >= 10.0) return SpeedCondition.moderate;
    if (mbps >= 2.0) return SpeedCondition.slow;
    return SpeedCondition.noThroughput;
  }

  String get label {
    switch (this) {
      case SpeedCondition.fast:
        return 'Fast';
      case SpeedCondition.moderate:
        return 'Moderate';
      case SpeedCondition.slow:
        return 'Slow / Congested';
      case SpeedCondition.noThroughput:
        return 'No Throughput';
      case SpeedCondition.noData:
        return 'No Speed Data';
    }
  }

  String get thresholdLabel {
    switch (this) {
      case SpeedCondition.fast:
        return '≥ 25 Mbps';
      case SpeedCondition.moderate:
        return '10–24.9 Mbps';
      case SpeedCondition.slow:
        return '2–9.9 Mbps';
      case SpeedCondition.noThroughput:
        return '< 2 Mbps';
      case SpeedCondition.noData:
        return 'Unmeasured';
    }
  }

  Color get color {
    switch (this) {
      case SpeedCondition.fast:
        return const Color(0xFF22C55E); // Green (#22c55e)
      case SpeedCondition.moderate:
        return const Color(0xFFEAB308); // Yellow (#eab308)
      case SpeedCondition.slow:
        return const Color(0xFFF97316); // Orange (#f97316)
      case SpeedCondition.noThroughput:
        return const Color(0xFFEF4444); // Red (#ef4444)
      case SpeedCondition.noData:
        return const Color(0xFF94A3B8); // Slate grey
    }
  }
}

/// Defines a physical room or corridor zone on a campus floor plan.
///
/// Coordinates ([left], [top], [width], [height]) are expressed in the
/// 1000 × 800 Cartesian floor plan coordinate space (`L.CRS.Simple` / `CrsSimple`)
/// so mobile scans and web heat maps align seamlessly.
class CampusRoom {
  final String id;
  final String campus;
  final String floor;
  final String floorPlanId;
  final String name;
  final String subtitle;
  final double left;
  final double top;
  final double width;
  final double height;
  final bool isCorridor;

  const CampusRoom({
    required this.id,
    required this.campus,
    required this.floor,
    required this.floorPlanId,
    required this.name,
    required this.subtitle,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.isCorridor = false,
  });

  /// Horizontal center in floor plan coordinates (0..1000).
  double get centerX => left + width / 2.0;

  /// Vertical center in floor plan coordinates (0..800).
  double get centerY => top + height / 2.0;

  /// Check whether a floor plan point (x, y) falls inside this room's bounds.
  bool containsPoint(double x, double y) {
    return x >= left && x <= (left + width) && y >= top && y <= (top + height);
  }
}

/// Aggregated network health summary (both RF `dBm` and Internet `Mbps` / `ms`)
/// for a single [CampusRoom].
class RoomSignalSummary {
  final CampusRoom room;
  final double? averageRssi;
  final double? averageDownloadMbps;
  final int? averageLatencyMs;
  final int? averageLinkSpeedMbps;
  final int telemetrySampleCount;
  final String? strongestBssid;
  final String? strongestSsid;
  final int? strongestRssi;
  final int manualReportCount;
  final String? latestManualQuality;
  final String? latestManualNotes;
  final DateTime? lastUpdated;

  const RoomSignalSummary({
    required this.room,
    this.averageRssi,
    this.averageDownloadMbps,
    this.averageLatencyMs,
    this.averageLinkSpeedMbps,
    this.telemetrySampleCount = 0,
    this.strongestBssid,
    this.strongestSsid,
    this.strongestRssi,
    this.manualReportCount = 0,
    this.latestManualQuality,
    this.latestManualNotes,
    this.lastUpdated,
  });

  /// Overall RF condition derived from average RSSI, falling back to latest manual report.
  SignalCondition get condition {
    if (averageRssi != null && telemetrySampleCount > 0) {
      return SignalCondition.fromRssi(averageRssi);
    }
    if (latestManualQuality != null) {
      return SignalCondition.fromQualityString(latestManualQuality);
    }
    return SignalCondition.noData;
  }

  /// Overall internet speed condition derived from average download Mbps (`PB15`).
  SpeedCondition get speedCondition {
    return SpeedCondition.fromMbps(averageDownloadMbps);
  }
}

/// Built-in CIIT campus floor and room geometry matching `sample-floor-plan.svg`
/// (`width: 1000`, `height: 800`, `floorPlanId: 'campus-building-fl5'`).
class CampusLayoutCatalog {
  static const double floorPlanWidth = 1000.0;
  static const double floorPlanHeight = 800.0;

  static const List<String> campuses = ['CIIT Main Campus'];

  static const Map<String, String> floorPlanIdsByFloor = {
    '4th Floor': 'campus-building-fl4',
    '5th Floor': 'campus-building-fl5',
    '6th Floor': 'campus-building-fl6',
  };

  static List<String> get floors => floorPlanIdsByFloor.keys.toList();

  static const List<CampusRoom> allRooms = [
    // -------------------------------------------------------------------------
    // 5th Floor (Matches whms-web/public/sample-floor-plan.svg)
    // -------------------------------------------------------------------------
    CampusRoom(
      id: 'fl5-room-501',
      campus: 'CIIT Main Campus',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Room 501',
      subtitle: 'Lecture Hall (50 seats)',
      left: 40,
      top: 40,
      width: 300,
      height: 220,
    ),
    CampusRoom(
      id: 'fl5-server-noc',
      campus: 'CIIT Main Campus',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Server & Network NOC',
      subtitle: 'Primary Distribution Frame',
      left: 40,
      top: 260,
      width: 300,
      height: 240,
    ),
    CampusRoom(
      id: 'fl5-comp-lab-1',
      campus: 'CIIT Main Campus',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Computer Lab 1',
      subtitle: 'High Density Workstations',
      left: 40,
      top: 500,
      width: 300,
      height: 260,
    ),
    CampusRoom(
      id: 'fl5-main-corridor',
      campus: 'CIIT Main Campus',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Main Corridor',
      subtitle: 'Central Hallway',
      left: 340,
      top: 40,
      width: 120,
      height: 720,
      isCorridor: true,
    ),
    CampusRoom(
      id: 'fl5-comp-lab-2',
      campus: 'CIIT Main Campus',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Computer Lab 2 & Innovation Hub',
      subtitle: 'Testing & Robotics Studio',
      left: 460,
      top: 40,
      width: 500,
      height: 340,
    ),
    CampusRoom(
      id: 'fl5-faculty-lounge',
      campus: 'CIIT Main Campus',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Faculty Lounge',
      subtitle: 'Staff Workstations',
      left: 460,
      top: 380,
      width: 250,
      height: 380,
    ),
    CampusRoom(
      id: 'fl5-conference-502',
      campus: 'CIIT Main Campus',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Conference 502',
      subtitle: 'Executive Meeting Room',
      left: 710,
      top: 380,
      width: 250,
      height: 380,
    ),

    // -------------------------------------------------------------------------
    // 4th Floor
    // -------------------------------------------------------------------------
    CampusRoom(
      id: 'fl4-room-401',
      campus: 'CIIT Main Campus',
      floor: '4th Floor',
      floorPlanId: 'campus-building-fl4',
      name: 'Room 401',
      subtitle: 'Multimedia Arts Studio',
      left: 40,
      top: 40,
      width: 300,
      height: 240,
    ),
    CampusRoom(
      id: 'fl4-room-402',
      campus: 'CIIT Main Campus',
      floor: '4th Floor',
      floorPlanId: 'campus-building-fl4',
      name: 'Room 402',
      subtitle: 'Animation & Drawing Lab',
      left: 40,
      top: 280,
      width: 300,
      height: 240,
    ),
    CampusRoom(
      id: 'fl4-library',
      campus: 'CIIT Main Campus',
      floor: '4th Floor',
      floorPlanId: 'campus-building-fl4',
      name: 'Learning Resource Center',
      subtitle: 'Campus Library & Study Zone',
      left: 40,
      top: 520,
      width: 300,
      height: 240,
    ),
    CampusRoom(
      id: 'fl4-main-corridor',
      campus: 'CIIT Main Campus',
      floor: '4th Floor',
      floorPlanId: 'campus-building-fl4',
      name: '4F Main Corridor',
      subtitle: 'Central Hallway',
      left: 340,
      top: 40,
      width: 120,
      height: 720,
      isCorridor: true,
    ),
    CampusRoom(
      id: 'fl4-mac-lab',
      campus: 'CIIT Main Campus',
      floor: '4th Floor',
      floorPlanId: 'campus-building-fl4',
      name: 'Mac Design Lab',
      subtitle: 'Digital Media Workstations',
      left: 460,
      top: 40,
      width: 500,
      height: 360,
    ),
    CampusRoom(
      id: 'fl4-student-lounge',
      campus: 'CIIT Main Campus',
      floor: '4th Floor',
      floorPlanId: 'campus-building-fl4',
      name: 'Student Collaboration Hub',
      subtitle: 'Open Study Area',
      left: 460,
      top: 400,
      width: 500,
      height: 360,
    ),

    // -------------------------------------------------------------------------
    // 6th Floor
    // -------------------------------------------------------------------------
    CampusRoom(
      id: 'fl6-room-601',
      campus: 'CIIT Main Campus',
      floor: '6th Floor',
      floorPlanId: 'campus-building-fl6',
      name: 'Room 601',
      subtitle: 'Software Engineering Lecture Room',
      left: 40,
      top: 40,
      width: 300,
      height: 360,
    ),
    CampusRoom(
      id: 'fl6-room-602',
      campus: 'CIIT Main Campus',
      floor: '6th Floor',
      floorPlanId: 'campus-building-fl6',
      name: 'Room 602',
      subtitle: 'Game Development Lab',
      left: 40,
      top: 400,
      width: 300,
      height: 360,
    ),
    CampusRoom(
      id: 'fl6-main-corridor',
      campus: 'CIIT Main Campus',
      floor: '6th Floor',
      floorPlanId: 'campus-building-fl6',
      name: '6F Main Corridor',
      subtitle: 'Central Hallway',
      left: 340,
      top: 40,
      width: 120,
      height: 720,
      isCorridor: true,
    ),
    CampusRoom(
      id: 'fl6-auditorium',
      campus: 'CIIT Main Campus',
      floor: '6th Floor',
      floorPlanId: 'campus-building-fl6',
      name: 'Multi-Purpose Hall',
      subtitle: 'Events & Assembly Area',
      left: 460,
      top: 40,
      width: 500,
      height: 720,
    ),
  ];

  static List<CampusRoom> roomsForFloor(String floor) {
    return allRooms.where((r) => r.floor == floor).toList();
  }

  static CampusRoom? findRoom({
    required String floor,
    required String roomName,
  }) {
    for (final room in allRooms) {
      if (room.floor == floor && room.name == roomName) {
        return room;
      }
    }
    return null;
  }

  static CampusRoom get defaultRoom => allRooms.first;
}
