import 'dart:convert';
import 'package:flutter/material.dart';

/// Map layer visualization mode.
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

  String get reportLabel {
    switch (this) {
      case SignalCondition.strong:
        return 'Fast / Smooth';
      case SignalCondition.moderate:
        return 'Moderate / Usable';
      case SignalCondition.weak:
        return 'Slow / Laggy';
      case SignalCondition.deadZone:
        return 'No Internet / Dead Zone';
      case SignalCondition.noData:
        return 'No Report';
    }
  }

  String get reportSubtitle {
    switch (this) {
      case SignalCondition.strong:
        return 'Fast loads, smooth video & calls';
      case SignalCondition.moderate:
        return 'Browsing works, occasional lag';
      case SignalCondition.weak:
        return 'Pages load slowly, buffering';
      case SignalCondition.deadZone:
        return 'Cannot connect or load anything';
      case SignalCondition.noData:
        return 'Unreported';
    }
  }

  Color get color {
    switch (this) {
      case SignalCondition.strong:
        return const Color(0xFF16A34A); // Vibrant Emerald Green
      case SignalCondition.moderate:
        return const Color(0xFFF59E0B); // Warm Rich Amber
      case SignalCondition.weak:
        return const Color(0xFFEA580C); // Deep Vibrant Orange
      case SignalCondition.deadZone:
        return const Color(0xFFDC2626); // Crisp Crimson Red
      case SignalCondition.noData:
        return const Color(0xFF94A3B8); // Slate grey
    }
  }
}

/// Internet download throughput classification aligned with `whms-web`.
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
        return const Color(0xFF16A34A); // Vibrant Emerald Green (#16a34a)
      case SpeedCondition.moderate:
        return const Color(0xFFF59E0B); // Warm Rich Amber (#f59e0b)
      case SpeedCondition.slow:
        return const Color(0xFFEA580C); // Deep Vibrant Orange (#ea580c)
      case SpeedCondition.noThroughput:
        return const Color(0xFFDC2626); // Crisp Crimson Red (#dc2626)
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
  final List<String> aliases;

  const CampusRoom({
    required this.id,
    this.campus = 'CIIT Interweave',
    required this.floor,
    required this.floorPlanId,
    required this.name,
    this.subtitle = '',
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.isCorridor = false,
    this.aliases = const [],
  });

  /// Horizontal center in floor plan coordinates (0..1000).
  double get centerX => left + width / 2.0;

  /// Vertical center in floor plan coordinates (0..800).
  double get centerY => top + height / 2.0;

  /// Check whether a floor plan point (x, y) falls inside this room's bounds.
  bool containsPoint(double x, double y) {
    return x >= left && x <= (left + width) && y >= top && y <= (top + height);
  }

  /// Matches a telemetry or manual report record to this room using the same rule
  /// as `recordMatchesRoom` in `whms-web/src/data/campusRooms.js`:
  /// - If [recordRoom] is non-empty, matches strictly by room name / aliases (never
  ///   leaking points across overlapping room rectangles).
  /// - Only falls back to [containsPoint] when [recordRoom] is empty.
  bool matchesRecord(String? recordRoom, {double? x, double? y}) {
    final trimmed = recordRoom?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      final recLower = trimmed.toLowerCase();
      final roomLower = name.trim().toLowerCase();
      if (recLower == roomLower) return true;
      for (final alias in aliases) {
        if (alias.trim().toLowerCase() == recLower) return true;
      }
      if (name == 'Room 604, 605, 606, 607' &&
          (recLower == 'room 604, 605, 606' || recLower == 'room 607')) {
        return true;
      }
      if (name == 'Room 501, 502' &&
          (recLower == 'room 501, 502 - hallway' ||
              recLower == 'room 501' ||
              recLower == 'room 502')) {
        return true;
      }
      if (name == 'Room 505, 506, 507' &&
          (recLower == 'room 505, 507 - hallway' ||
              recLower == 'room 505, 506, 507 - hallway')) {
        return true;
      }
      if (name == 'Room 601, 602' &&
          (recLower == 'room 601, 602 - hallway' ||
              recLower == 'room 601 - inside' ||
              recLower == 'room 602 - inside')) {
        return true;
      }
      if (name == 'Room 603' &&
          recLower == 'room 603 - hallway (just outside the room)') {
        return true;
      }
      return false;
    }
    if (x != null && y != null) {
      return containsPoint(x, y);
    }
    return false;
  }

  factory CampusRoom.fromMap(
    Map<String, dynamic> map, {
    String? fallbackCampus,
    String? fallbackFloor,
    String? fallbackFloorPlanId,
  }) {
    final name = (map['name'] as String?)?.trim() ?? 'Zone';
    final rawSubtitle = (map['subtitle'] as String?)?.trim() ?? '';
    final floor =
        (map['floor'] as String?)?.trim() ?? fallbackFloor ?? '5th Floor';
    final floorPlanId = (map['floorPlanId'] as String?)?.trim() ??
        fallbackFloorPlanId ??
        'campus-building-fl5';
    final id = (map['id'] as String?)?.trim() ??
        '$floorPlanId-${name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}';

    final left = (map['left'] as num?)?.toDouble() ?? 180.0;
    final top = (map['top'] as num?)?.toDouble() ?? 140.0;
    final width = (map['width'] as num?)?.toDouble() ?? 280.0;
    final height = (map['height'] as num?)?.toDouble() ?? 160.0;

    final isCorridor = map['isCorridor'] == true ||
        name.toLowerCase().contains('hallway') ||
        name.toLowerCase().contains('corridor');

    final rawAliases = map['aliases'];
    final parsedAliases = rawAliases is List
        ? rawAliases
            .map((a) => a?.toString().trim() ?? '')
            .where((a) => a.isNotEmpty)
            .toList()
        : const <String>[];

    return CampusRoom(
      id: id,
      campus: (map['campus'] as String?)?.trim().isNotEmpty == true
          ? (map['campus'] as String).trim()
          : (fallbackCampus ?? 'CIIT Interweave'),
      floor: floor,
      floorPlanId: floorPlanId,
      name: name,
      subtitle: rawSubtitle.isNotEmpty ? rawSubtitle : 'Room Zone',
      left: left,
      top: top,
      width: width,
      height: height,
      isCorridor: isCorridor,
      aliases: parsedAliases,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'campus': campus,
      'floor': floor,
      'floorPlanId': floorPlanId,
      'name': name,
      'subtitle': subtitle,
      'left': left,
      'top': top,
      'width': width,
      'height': height,
      'centerX': centerX.round(),
      'centerY': centerY.round(),
      'isCorridor': isCorridor,
      if (aliases.isNotEmpty) 'aliases': aliases,
    };
  }
}

/// Floor plan metadata synchronized from `whms-web` via Firestore `floorPlans/{id}`.
class CampusFloorPlan {
  final String id;
  final String floorPlanId;
  final String floor;
  final String name;
  final String building;
  final String? fileUrl;
  final double width;
  final double height;
  final bool isBuiltIn;
  final List<CampusRoom>? customZones;

  const CampusFloorPlan({
    required this.id,
    required this.floorPlanId,
    required this.floor,
    required this.name,
    this.building = 'Interweave',
    this.fileUrl,
    this.width = 1000.0,
    this.height = 800.0,
    this.isBuiltIn = false,
    this.customZones,
  });

  String get campusName {
    final trimmed = building.trim();
    if (trimmed.isEmpty) return 'CIIT Interweave';
    if (trimmed.toLowerCase().startsWith('ciit')) return trimmed;
    return 'CIIT $trimmed';
  }

  /// Bundled offline fallback SVG asset path for built-in campus floors.
  String get bundledAssetPath => 'assets/floor-plans/$floorPlanId.svg';

  factory CampusFloorPlan.fromMap(
    Map<String, dynamic> map, {
    String? docId,
  }) {
    final rawId = (docId ?? map['id'] as String?)?.trim() ?? '';
    final fpId = (map['floorPlanId'] as String?)?.trim().isNotEmpty == true
        ? (map['floorPlanId'] as String).trim()
        : (rawId.isNotEmpty ? rawId : 'campus-building-fl5');
    final floor = (map['floor'] as String?)?.trim().isNotEmpty == true
        ? (map['floor'] as String).trim()
        : ((map['floorLabel'] as String?)?.trim().isNotEmpty == true
              ? (map['floorLabel'] as String).trim()
              : ((map['name'] as String?)?.trim() ?? fpId));
    final building = (map['building'] as String?)?.trim().isNotEmpty == true
        ? (map['building'] as String).trim()
        : 'Interweave';
    final name = (map['name'] as String?)?.trim().isNotEmpty == true
        ? (map['name'] as String).trim()
        : 'CIIT $building - $floor';

    final rawZones = map['customZones'];
    List<CampusRoom>? parsedZones;
    if (rawZones is List) {
      parsedZones = rawZones
          .whereType<Map>()
          .map(
            (z) => CampusRoom.fromMap(
              Map<String, dynamic>.from(z),
              fallbackCampus: building.toLowerCase().startsWith('ciit')
                  ? building
                  : 'CIIT $building',
              fallbackFloor: floor,
              fallbackFloorPlanId: fpId,
            ),
          )
          .toList();
    }

    return CampusFloorPlan(
      id: rawId.isNotEmpty ? rawId : fpId,
      floorPlanId: fpId,
      floor: floor,
      name: name,
      building: building,
      fileUrl: (map['fileUrl'] as String?) ??
          (map['floorPlanUrl'] as String?) ??
          (map['imageUrl'] as String?),
      width: (map['width'] as num?)?.toDouble() ??
          (map['widthPx'] as num?)?.toDouble() ??
          1000.0,
      height: (map['height'] as num?)?.toDouble() ??
          (map['heightPx'] as num?)?.toDouble() ??
          800.0,
      isBuiltIn: map['isBuiltIn'] == true,
      customZones: parsedZones,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'floorPlanId': floorPlanId,
      'floor': floor,
      'name': name,
      'building': building,
      if (fileUrl != null) 'fileUrl': fileUrl,
      'width': width,
      'height': height,
      'isBuiltIn': isBuiltIn,
      if (customZones != null)
        'customZones': customZones!.map((r) => r.toMap()).toList(),
    };
  }

  String toJson() => jsonEncode(toMap());

  CampusFloorPlan mergeWith(CampusFloorPlan override) {
    return CampusFloorPlan(
      id: id,
      floorPlanId: override.floorPlanId.isNotEmpty
          ? override.floorPlanId
          : floorPlanId,
      floor: override.floor.isNotEmpty ? override.floor : floor,
      name: override.name.isNotEmpty ? override.name : name,
      building: override.building.isNotEmpty ? override.building : building,
      fileUrl: override.fileUrl ?? fileUrl,
      width: override.width > 0 ? override.width : width,
      height: override.height > 0 ? override.height : height,
      isBuiltIn: isBuiltIn,
      customZones: override.customZones ?? customZones,
    );
  }
}

/// Registered Campus Access Point managed from `whms-web` (`access_points/{bssid}`).
class RegisteredAccessPoint {
  final String bssid;
  final String label;
  final String ssid;
  final String floor;
  final String floorPlanId;
  final String room;
  final double x;
  final double y;
  final String status; // 'active' | 'inactive' | 'faulty'
  final int? frequency;
  final int? peakRssi;

  const RegisteredAccessPoint({
    required this.bssid,
    required this.label,
    this.ssid = 'Student_CIIT',
    required this.floor,
    required this.floorPlanId,
    required this.room,
    required this.x,
    required this.y,
    this.status = 'active',
    this.frequency,
    this.peakRssi,
  });

  bool get isActive => status.toLowerCase() == 'active';

  factory RegisteredAccessPoint.fromMap(
    Map<String, dynamic> map, {
    String? docId,
  }) {
    final rawBssid =
        (map['bssid'] as String?) ?? docId ?? '';
    final normalizedBssid = rawBssid.trim().toLowerCase();
    final floorPlanId =
        (map['floorPlanId'] as String?)?.trim().isNotEmpty == true
            ? (map['floorPlanId'] as String).trim()
            : 'campus-building-fl5';
    final floor = (map['floor'] as String?)?.trim().isNotEmpty == true
        ? (map['floor'] as String).trim()
        : CampusLayoutCatalog.floorNameForPlanId(floorPlanId);

    return RegisteredAccessPoint(
      bssid: normalizedBssid,
      label: (map['label'] as String?)?.trim().isNotEmpty == true
          ? (map['label'] as String).trim()
          : normalizedBssid,
      ssid: (map['ssid'] as String?)?.trim().isNotEmpty == true
          ? (map['ssid'] as String).trim()
          : 'Student_CIIT',
      floor: floor,
      floorPlanId: floorPlanId,
      room: (map['room'] as String?)?.trim() ?? '',
      x: (map['x'] as num?)?.toDouble() ?? 500.0,
      y: (map['y'] as num?)?.toDouble() ?? 400.0,
      status: (map['status'] as String?)?.trim().toLowerCase() ?? 'active',
      frequency: (map['frequency'] as num?)?.toInt(),
      peakRssi: (map['peakRssi'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'bssid': bssid,
      'label': label,
      'ssid': ssid,
      'floor': floor,
      'floorPlanId': floorPlanId,
      'room': room,
      'x': x,
      'y': y,
      'status': status,
      if (frequency != null) 'frequency': frequency,
      if (peakRssi != null) 'peakRssi': peakRssi,
    };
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

  /// Overall internet speed condition derived from average download Mbps.
  SpeedCondition get speedCondition {
    return SpeedCondition.fromMbps(averageDownloadMbps);
  }
}

/// Live CIIT Interweave campus layout, floor plans (`fl1`–`fl7`), room zones,
/// and registered Access Points synchronized with Cloud Firestore and backed
/// by offline built-in + SQLite fallbacks.
class CampusLayoutCatalog extends ChangeNotifier {
  CampusLayoutCatalog._internal() {
    _rebuildMergedState();
  }

  static final CampusLayoutCatalog instance = CampusLayoutCatalog._internal();

  static const double floorPlanWidth = 1000.0;
  static const double floorPlanHeight = 800.0;

  static const List<String> campuses = ['CIIT Interweave'];

  /// Built-in 7-floor definitions matching `whms-web/src/data/scoutedCampusData.js`.
  static const List<CampusFloorPlan> builtInFloorPlans = [
    CampusFloorPlan(
      id: 'campus-building-fl1',
      floorPlanId: 'campus-building-fl1',
      floor: '1st Floor',
      name: 'CIIT Interweave - 1st Floor',
      building: 'Interweave',
      isBuiltIn: true,
    ),
    CampusFloorPlan(
      id: 'campus-building-fl2',
      floorPlanId: 'campus-building-fl2',
      floor: '2nd Floor',
      name: 'CIIT Interweave - 2nd Floor',
      building: 'Interweave',
      isBuiltIn: true,
    ),
    CampusFloorPlan(
      id: 'campus-building-fl3',
      floorPlanId: 'campus-building-fl3',
      floor: '3rd Floor',
      name: 'CIIT Interweave - 3rd Floor',
      building: 'Interweave',
      isBuiltIn: true,
    ),
    CampusFloorPlan(
      id: 'campus-building-fl4',
      floorPlanId: 'campus-building-fl4',
      floor: '4th Floor',
      name: 'CIIT Interweave - 4th Floor',
      building: 'Interweave',
      isBuiltIn: true,
    ),
    CampusFloorPlan(
      id: 'campus-building-fl5',
      floorPlanId: 'campus-building-fl5',
      floor: '5th Floor',
      name: 'CIIT Interweave - 5th Floor',
      building: 'Interweave',
      isBuiltIn: true,
    ),
    CampusFloorPlan(
      id: 'campus-building-fl6',
      floorPlanId: 'campus-building-fl6',
      floor: '6th Floor',
      name: 'CIIT Interweave - 6th Floor',
      building: 'Interweave',
      isBuiltIn: true,
    ),
    CampusFloorPlan(
      id: 'campus-building-fl7',
      floorPlanId: 'campus-building-fl7',
      floor: '7th Floor',
      name: 'CIIT Interweave - 7th Floor',
      building: 'Interweave',
      isBuiltIn: true,
    ),
    CampusFloorPlan(
      id: 'campus-building-fl8',
      floorPlanId: 'campus-building-fl8',
      floor: '8th Floor/Bleachers',
      name: 'CIIT Interweave - 8th Floor/Bleachers',
      building: 'Interweave',
      isBuiltIn: true,
    ),
  ];

  /// Built-in 8-floor CIIT Interweave room & hallway bounds (`1000 x 800` SVG grid).
  static const List<CampusRoom> builtInRooms = [
    // 1st Floor (campus-building-fl1)
    CampusRoom(
      id: 'fl1-garage',
      campus: 'CIIT Interweave',
      floor: '1st Floor',
      floorPlanId: 'campus-building-fl1',
      name: 'Garage',
      subtitle: 'Ground Floor Parking & Exterior Entry',
      left: 187,
      top: 86,
      width: 287,
      height: 683,
    ),
    CampusRoom(
      id: 'fl1-lobby',
      campus: 'CIIT Interweave',
      floor: '1st Floor',
      floorPlanId: 'campus-building-fl1',
      name: '1st Floor - Lobby',
      subtitle: 'Main Entrance & Security Concourse',
      left: 470,
      top: 428,
      width: 350,
      height: 340,
    ),

    // 2nd Floor (campus-building-fl2)
    CampusRoom(
      id: 'fl2-reception',
      campus: 'CIIT Interweave',
      floor: '2nd Floor',
      floorPlanId: 'campus-building-fl2',
      name: '2nd Floor - Reception',
      subtitle: 'Front Desk & Waiting Lounge',
      left: 329,
      top: 426,
      width: 343,
      height: 180,
    ),
    CampusRoom(
      id: 'fl2-lib-right',
      campus: 'CIIT Interweave',
      floor: '2nd Floor',
      floorPlanId: 'campus-building-fl2',
      name: '2nd Floor - Library Right Wing',
      subtitle: 'Main Reading & Study Area',
      left: 180,
      top: 93,
      width: 640,
      height: 334,
    ),
    CampusRoom(
      id: 'fl2-lib-cubicle',
      campus: 'CIIT Interweave',
      floor: '2nd Floor',
      floorPlanId: 'campus-building-fl2',
      name: '2nd Floor - Library (Private Cubicle)',
      subtitle: 'Individual Focus Study Pods',
      left: 181,
      top: 427,
      width: 148,
      height: 178,
    ),
    CampusRoom(
      id: 'fl2-lib-left',
      campus: 'CIIT Interweave',
      floor: '2nd Floor',
      floorPlanId: 'campus-building-fl2',
      name: '2nd Floor - Library Left Wing',
      subtitle: 'Archive & Quiet Study Wing',
      left: 180,
      top: 606,
      width: 640,
      height: 163,
    ),

    // 3rd Floor (campus-building-fl3)
    CampusRoom(
      id: 'fl3-datacenter-hall',
      campus: 'CIIT Interweave',
      floor: '3rd Floor',
      floorPlanId: 'campus-building-fl3',
      name: '3rd Floor - Data Center and Bathroom Hallway',
      subtitle: 'Server Core & North Restroom Corridor',
      left: 182,
      top: 31,
      width: 382,
      height: 345,
      isCorridor: true,
    ),
    CampusRoom(
      id: 'fl3-gaming',
      campus: 'CIIT Interweave',
      floor: '3rd Floor',
      floorPlanId: 'campus-building-fl3',
      name: '3rd Floor - Gaming Area',
      subtitle: 'Student Recreation & Esports Lounge',
      left: 467,
      top: 374,
      width: 148,
      height: 262,
    ),
    CampusRoom(
      id: 'fl3-meeting-hall',
      campus: 'CIIT Interweave',
      floor: '3rd Floor',
      floorPlanId: 'campus-building-fl3',
      name: '3rd Floor - Meeting Rooms Hallway',
      subtitle: 'Conference & Collaboration Corridor',
      left: 181,
      top: 635,
      width: 640,
      height: 135,
      isCorridor: true,
    ),

    // 4th Floor (campus-building-fl4)
    CampusRoom(
      id: 'fl4-room-401',
      campus: 'CIIT Interweave',
      floor: '4th Floor',
      floorPlanId: 'campus-building-fl4',
      name: 'Room 401',
      subtitle: 'Lecture Classroom 401',
      left: 502,
      top: 611,
      width: 320,
      height: 160,
    ),
    CampusRoom(
      id: 'fl4-room-402-403-hall',
      campus: 'CIIT Interweave',
      floor: '4th Floor',
      floorPlanId: 'campus-building-fl4',
      name: 'Room 402, 403 - Hallway',
      subtitle: 'Classrooms 402 & 403 Main Corridor',
      left: 181,
      top: 366,
      width: 321,
      height: 407,
      isCorridor: true,
    ),

    // 5th Floor (campus-building-fl5)
    CampusRoom(
      id: 'fl5-room-501-502',
      campus: 'CIIT Interweave',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Room 501, 502',
      subtitle: 'Bottom Labs 501 & 502 (shared AP)',
      left: 180,
      top: 610,
      width: 640,
      height: 160,
    ),
    CampusRoom(
      id: 'fl5-room-503',
      campus: 'CIIT Interweave',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Room 503',
      subtitle: 'Computer Laboratory (Lower-Middle Left)',
      left: 180,
      top: 450,
      width: 290,
      height: 160,
    ),
    CampusRoom(
      id: 'fl5-room-504',
      campus: 'CIIT Interweave',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Room 504',
      subtitle: 'Lecture Room (Upper-Middle Left)',
      left: 180,
      top: 295,
      width: 290,
      height: 155,
    ),
    CampusRoom(
      id: 'fl5-room-505-506-507',
      campus: 'CIIT Interweave',
      floor: '5th Floor',
      floorPlanId: 'campus-building-fl5',
      name: 'Room 505, 506, 507',
      subtitle: 'Upper Rooms 505-507 (shared AP)',
      left: 180,
      top: 140,
      width: 640,
      height: 270,
    ),

    // 6th Floor (campus-building-fl6)
    CampusRoom(
      id: 'fl6-601-602',
      campus: 'CIIT Interweave',
      floor: '6th Floor',
      floorPlanId: 'campus-building-fl6',
      name: 'Room 601, 602',
      subtitle: 'Bottom Labs 601 & 602 (shared AP)',
      left: 180,
      top: 610,
      width: 640,
      height: 160,
    ),
    CampusRoom(
      id: 'fl6-603',
      campus: 'CIIT Interweave',
      floor: '6th Floor',
      floorPlanId: 'campus-building-fl6',
      name: 'Room 603',
      subtitle: 'Computer Laboratory 603 & Lobby Corridor',
      left: 180,
      top: 450,
      width: 290,
      height: 160,
    ),
    CampusRoom(
      id: 'fl6-604-605-606-607',
      campus: 'CIIT Interweave',
      floor: '6th Floor',
      floorPlanId: 'campus-building-fl6',
      name: 'Room 604, 605, 606, 607',
      subtitle: 'Upper West & Upper-Right Labs 604–607',
      left: 182,
      top: 141,
      width: 642,
      height: 311,
    ),

    // 7th Floor (campus-building-fl7)
    CampusRoom(
      id: 'fl7-right-side',
      campus: 'CIIT Interweave',
      floor: '7th Floor',
      floorPlanId: 'campus-building-fl7',
      name: '7th Floor - Right Side',
      subtitle: 'Gymnasium East Court',
      left: 181,
      top: 31,
      width: 469,
      height: 420,
    ),
    CampusRoom(
      id: 'fl7-facilities',
      campus: 'CIIT Interweave',
      floor: '7th Floor',
      floorPlanId: 'campus-building-fl7',
      name: '7th Floor - Facilities Department (left side)',
      subtitle: 'Campus Operations & Facilities Office',
      left: 180,
      top: 450,
      width: 641,
      height: 321,
    ),
    CampusRoom(
      id: 'fl7-bathroom-side',
      campus: 'CIIT Interweave',
      floor: '7th Floor',
      floorPlanId: 'campus-building-fl7',
      name: '7th Floor - Bathroom Side',
      subtitle: 'East Shower & Restroom Wing',
      left: 650,
      top: 29,
      width: 170,
      height: 365,
    ),

    // 8th Floor / Bleachers (campus-building-fl8)
    CampusRoom(
      id: 'fl8-bleachers',
      campus: 'CIIT Interweave',
      floor: '8th Floor/Bleachers',
      floorPlanId: 'campus-building-fl8',
      name: 'Bleachers - Right Side',
      subtitle: '8th Floor East Spectator Seating Zone',
      left: 599,
      top: 31,
      width: 222,
      height: 448,
    ),
  ];

  List<CampusFloorPlan> _syncedFloorPlanOverrides = const [];
  List<RegisteredAccessPoint> _syncedAccessPoints = const [];

  List<CampusFloorPlan> _mergedFloorPlans = const [];
  List<CampusRoom> _mergedRooms = const [];
  List<RegisteredAccessPoint> _mergedAccessPoints = const [];
  Map<String, RegisteredAccessPoint> _apByBssid = const {};

  void _rebuildMergedState() {
    final overrideById = <String, CampusFloorPlan>{};
    for (final fp in _syncedFloorPlanOverrides) {
      overrideById[fp.id] = fp;
      overrideById[fp.floorPlanId] = fp;
    }

    final builtInIds = builtInFloorPlans.map((f) => f.id).toSet();

    final mergedPlans = <CampusFloorPlan>[
      for (final builtIn in builtInFloorPlans)
        overrideById[builtIn.id] != null
            ? builtIn.mergeWith(overrideById[builtIn.id]!)
            : builtIn,
    ];

    for (final custom in _syncedFloorPlanOverrides) {
      if (!builtInIds.contains(custom.id) &&
          !builtInIds.contains(custom.floorPlanId)) {
        mergedPlans.add(custom);
      }
    }

    final mergedRoomList = <CampusRoom>[];
    for (final plan in mergedPlans) {
      if (plan.customZones != null) {
        final filteredZones = plan.floorPlanId == 'campus-building-fl7'
            ? plan.customZones!.where(
                (z) => !z.name.toLowerCase().contains('bleachers'),
              )
            : plan.customZones!;
        mergedRoomList.addAll(
          filteredZones.map(
            (z) => CampusRoom(
              id: z.id,
              campus: z.campus,
              floor: plan.floor,
              floorPlanId: plan.floorPlanId,
              name: z.name,
              subtitle: z.subtitle,
              left: z.left,
              top: z.top,
              width: z.width,
              height: z.height,
              isCorridor: z.isCorridor,
              aliases: z.aliases,
            ),
          ),
        );
      } else {
        mergedRoomList.addAll(
          builtInRooms.where((r) => r.floorPlanId == plan.floorPlanId),
        );
      }
    }

    // Registered Access Points come strictly from Cloud Firestore (or its local cache)
    final apMap = <String, RegisteredAccessPoint>{};
    for (final ap in _syncedAccessPoints) {
      if (ap.bssid.isNotEmpty) {
        apMap[ap.bssid.toLowerCase()] = ap;
      }
    }

    _mergedFloorPlans = List.unmodifiable(mergedPlans);
    _mergedRooms = List.unmodifiable(mergedRoomList);
    _apByBssid = Map.unmodifiable(apMap);
    _mergedAccessPoints = List.unmodifiable(apMap.values.toList());
  }

  /// Apply cached or live Firestore floor plans & access points to the catalog.
  void applySyncedCatalog({
    List<CampusFloorPlan>? floorPlans,
    List<RegisteredAccessPoint>? accessPoints,
  }) {
    bool changed = false;
    if (floorPlans != null) {
      _syncedFloorPlanOverrides = floorPlans;
      changed = true;
    }
    if (accessPoints != null) {
      _syncedAccessPoints = accessPoints;
      changed = true;
    }
    if (changed) {
      _rebuildMergedState();
      notifyListeners();
    }
  }

  /// Reset to built-in defaults (useful in unit tests).
  void resetToBuiltIn() {
    _syncedFloorPlanOverrides = const [];
    _syncedAccessPoints = const [];
    _rebuildMergedState();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Static convenience accessors backed by live merged singleton state
  // ---------------------------------------------------------------------------

  static List<CampusFloorPlan> get floorPlans => instance._mergedFloorPlans;

  static Map<String, String> get floorPlanIdsByFloor => {
        for (final fp in instance._mergedFloorPlans) fp.floor: fp.floorPlanId,
      };

  static List<String> get floors =>
      instance._mergedFloorPlans.map((fp) => fp.floor).toList();

  static List<CampusRoom> get allRooms => instance._mergedRooms;

  static List<RegisteredAccessPoint> get accessPoints =>
      instance._mergedAccessPoints;

  static String floorNameForPlanId(String floorPlanId) {
    for (final fp in instance._mergedFloorPlans) {
      if (fp.floorPlanId == floorPlanId || fp.id == floorPlanId) {
        return fp.floor;
      }
    }
    return '5th Floor';
  }

  static CampusFloorPlan? floorPlanById(String floorPlanId) {
    for (final fp in instance._mergedFloorPlans) {
      if (fp.floorPlanId == floorPlanId || fp.id == floorPlanId) {
        return fp;
      }
    }
    return null;
  }

  static CampusFloorPlan? floorPlanForFloor(String floor) {
    for (final fp in instance._mergedFloorPlans) {
      if (fp.floor == floor) return fp;
    }
    return null;
  }

  static List<CampusRoom> roomsForFloor(String floor) {
    return instance._mergedRooms.where((r) => r.floor == floor).toList();
  }

  static List<CampusRoom> roomsForFloorPlan(String floorPlanId) {
    return instance._mergedRooms
        .where((r) => r.floorPlanId == floorPlanId)
        .toList();
  }

  static List<RegisteredAccessPoint> accessPointsForFloorPlan(
    String floorPlanId, {
    bool includeInactive = true,
  }) {
    return instance._mergedAccessPoints.where((ap) {
      if (ap.floorPlanId != floorPlanId) return false;
      return includeInactive || ap.isActive;
    }).toList();
  }

  static CampusRoom? findRoom({
    required String floor,
    required String roomName,
  }) {
    final normalized = roomName.trim().toLowerCase();
    for (final room in instance._mergedRooms) {
      if (room.floor == floor && room.name.trim().toLowerCase() == normalized) {
        return room;
      }
    }
    return null;
  }

  static RegisteredAccessPoint? findAccessPointByBssid(String? bssid) {
    if (bssid == null || bssid.trim().isEmpty) return null;
    return instance._apByBssid[bssid.trim().toLowerCase()];
  }

  /// Given BSSIDs sorted strongest-first, returns the first matching registered
  /// Access Point (preferring active APs) along with its resolved [CampusRoom].
  static ({RegisteredAccessPoint ap, CampusRoom? room})? matchBestAccessPoint(
    Iterable<String> bssidsStrongestFirst,
  ) {
    RegisteredAccessPoint? fallbackInactive;
    for (final raw in bssidsStrongestFirst) {
      final ap = findAccessPointByBssid(raw);
      if (ap == null) continue;
      if (ap.isActive) {
        return (ap: ap, room: resolveRoomForAccessPoint(ap));
      }
      fallbackInactive ??= ap;
    }
    if (fallbackInactive != null) {
      return (
        ap: fallbackInactive,
        room: resolveRoomForAccessPoint(fallbackInactive),
      );
    }
    return null;
  }

  static CampusRoom? resolveRoomForAccessPoint(RegisteredAccessPoint ap) {
    // 1. Exact name match on the same floorPlanId
    for (final room in instance._mergedRooms) {
      if (room.floorPlanId == ap.floorPlanId &&
          room.name.trim().toLowerCase() == ap.room.trim().toLowerCase()) {
        return room;
      }
    }
    // 2. Spatial point containment fallback
    for (final room in instance._mergedRooms) {
      if (room.floorPlanId == ap.floorPlanId &&
          room.containsPoint(ap.x, ap.y)) {
        return room;
      }
    }
    // 3. First room on that floor
    final floorRooms = roomsForFloorPlan(ap.floorPlanId);
    return floorRooms.isNotEmpty ? floorRooms.first : null;
  }

  static CampusRoom get defaultRoom {
    for (final room in instance._mergedRooms) {
      if (room.floorPlanId == 'campus-building-fl5' &&
          room.name == 'Room 501, 502') {
        return room;
      }
    }
    if (instance._mergedRooms.isNotEmpty) {
      return instance._mergedRooms.first;
    }
    return builtInRooms.first;
  }
}
