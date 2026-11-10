import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../models/campus_room.dart';
import '../../models/manual_report.dart';
import '../../models/wifi_scan_record.dart';
import '../../services/local_db_helper.dart';

/// Mobile Heat Map Viewer & Interactive Room Inspector (PB07).
///
/// Renders the campus floor plan layout using `flutter_map` (`CrsSimple`),
/// shading each room according to its real network conditions (merged from
/// Firestore and local SQLite cache). No user pin is required—users simply
/// tap any room on the floor plan to inspect its signal metrics, strongest
/// BSSID, or launch a scan / manual report for that room.
class MobileHeatMapScreen extends StatefulWidget {
  final ValueChanged<CampusRoom> onScanRoomRequested;
  final ValueChanged<CampusRoom> onReportRoomRequested;

  const MobileHeatMapScreen({
    super.key,
    required this.onScanRoomRequested,
    required this.onReportRoomRequested,
  });

  @override
  State<MobileHeatMapScreen> createState() => _MobileHeatMapScreenState();
}

class _MobileHeatMapScreenState extends State<MobileHeatMapScreen> {
  String _selectedFloor = '5th Floor';
  Map<String, RoomSignalSummary> _roomSummaries = {};
  bool _isLoading = true;

  List<WifiScanRecord> _cloudTelemetry = [];
  List<ManualReport> _cloudReports = [];

  StreamSubscription<void>? _dbSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _telemetrySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _reportsSub;

  @override
  void initState() {
    super.initState();
    _dbSub = LocalDbHelper.instance.onDatabaseChanged.listen((_) {
      _refreshRoomSummaries();
    });
    _subscribeToCloudData();
    _refreshRoomSummaries();
  }

  void _subscribeToCloudData() {
    try {
      _telemetrySub = FirebaseFirestore.instance
          .collection('telemetry')
          .limit(500)
          .snapshots()
          .listen(
            (snap) {
              _cloudTelemetry = snap.docs
                  .map(
                    (d) => WifiScanRecord.fromFirestore(d.data(), docId: d.id),
                  )
                  .toList();
              _refreshRoomSummaries();
            },
            onError: (_) {
              // Offline or rules restricted — local SQLite remains active
            },
          );

      _reportsSub = FirebaseFirestore.instance
          .collection('manual_reports')
          .limit(200)
          .snapshots()
          .listen(
            (snap) {
              _cloudReports = snap.docs
                  .map(
                    (d) => ManualReport.fromFirestore(d.data(), docId: d.id),
                  )
                  .toList();
              _refreshRoomSummaries();
            },
            onError: (_) {},
          );
    } catch (_) {
      // Safe fallback when offline
    }
  }

  Future<void> _refreshRoomSummaries() async {
    final summaries = await LocalDbHelper.instance.buildRoomSummaries(
      floor: _selectedFloor,
      cloudTelemetry: _cloudTelemetry,
      cloudReports: _cloudReports,
    );
    if (mounted) {
      setState(() {
        _roomSummaries = summaries;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _dbSub?.cancel();
    _telemetrySub?.cancel();
    _reportsSub?.cancel();
    super.dispose();
  }

  /// Convert floor plan SVG coordinates (x: 0..1000, y: 0..800) to valid
  /// `LatLng` coordinates (lat: 0..80, lng: 0..100) for `CrsSimple`.
  LatLng _toMapLatLng(double svgX, double svgY) {
    final lat = (CampusLayoutCatalog.floorPlanHeight - svgY) / 10.0;
    final lng = svgX / 10.0;
    return LatLng(lat, lng);
  }

  /// Convert a `LatLng` tap back to floor plan SVG coordinates (x: 0..1000, y: 0..800).
  Offset _fromMapLatLng(LatLng point) {
    final svgX = point.longitude * 10.0;
    final svgY = CampusLayoutCatalog.floorPlanHeight - (point.latitude * 10.0);
    return Offset(svgX, svgY);
  }

  void _handleMapTap(TapPosition tapPosition, LatLng point) {
    final svgOffset = _fromMapLatLng(point);
    final rooms = CampusLayoutCatalog.roomsForFloor(_selectedFloor);
    for (final room in rooms) {
      if (room.containsPoint(svgOffset.dx, svgOffset.dy)) {
        final summary =
            _roomSummaries[room.id] ?? RoomSignalSummary(room: room);
        _showRoomConditionsSheet(summary);
        return;
      }
    }
  }

  void _showRoomConditionsSheet(RoomSignalSummary summary) {
    final room = summary.room;
    final cond = summary.condition;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            room.name,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${room.floor} • ${room.subtitle}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: cond.color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: cond.color),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: cond.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            cond.label.toUpperCase(),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: cond == SignalCondition.noData
                                  ? const Color(0xFF475569)
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TELEMETRY METRICS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.6,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _MetricTile(
                              label: 'Average RSSI',
                              value: summary.averageRssi != null
                                  ? '${summary.averageRssi!.toStringAsFixed(1)} dBm'
                                  : 'No scans yet',
                            ),
                          ),
                          Expanded(
                            child: _MetricTile(
                              label: 'Samples Recorded',
                              value: '${summary.telemetrySampleCount} readings',
                            ),
                          ),
                        ],
                      ),
                      if (summary.strongestBssid != null) ...[
                        const Divider(height: 20),
                        Row(
                          children: [
                            const Icon(
                              Icons.router_outlined,
                              size: 18,
                              color: Color(0xFF2563EB),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Strongest AP: ${summary.strongestSsid ?? "<hidden>"} (${summary.strongestRssi} dBm)',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  Text(
                                    'BSSID: ${summary.strongestBssid}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontFamily: 'monospace',
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Copy BSSID',
                              icon: const Icon(Icons.copy, size: 18),
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: summary.strongestBssid!),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Copied BSSID ${summary.strongestBssid}',
                                    ),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'COMMUNITY REPORTS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.6,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        summary.manualReportCount > 0
                            ? '${summary.manualReportCount} report(s) • Latest: ${SignalCondition.fromQualityString(summary.latestManualQuality).label}'
                            : 'No manual reports submitted for this room yet.',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      if (summary.latestManualNotes != null &&
                          summary.latestManualNotes!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '"${summary.latestManualNotes}"',
                          style: const TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          widget.onScanRoomRequested(room);
                        },
                        icon: const Icon(Icons.radar),
                        label: const Text('Scan Room'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          widget.onReportRoomRequested(room);
                        },
                        icon: const Icon(Icons.rate_review_outlined),
                        label: const Text('Report Signal'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Polygon> _buildFloorPolygons(List<CampusRoom> rooms) {
    final polygons = <Polygon>[
      // Outer building shell (x: 40..960, y: 40..760)
      Polygon(
        points: [
          _toMapLatLng(40, 40),
          _toMapLatLng(960, 40),
          _toMapLatLng(960, 760),
          _toMapLatLng(40, 760),
        ],
        color: const Color(0xFFF8FAFC),
        borderColor: const Color(0xFF1E293B),
        borderStrokeWidth: 3.0,
      ),
    ];

    for (final room in rooms) {
      final summary = _roomSummaries[room.id];
      final cond = summary?.condition ?? SignalCondition.noData;
      final fillAlpha = cond == SignalCondition.noData
          ? (room.isCorridor ? 0.18 : 0.12)
          : 0.42;

      polygons.add(
        Polygon(
          points: [
            _toMapLatLng(room.left, room.top),
            _toMapLatLng(room.left + room.width, room.top),
            _toMapLatLng(room.left + room.width, room.top + room.height),
            _toMapLatLng(room.left, room.top + room.height),
          ],
          color: cond.color.withValues(alpha: fillAlpha),
          borderColor: const Color(0xFF334155),
          borderStrokeWidth: 2.0,
        ),
      );
    }

    return polygons;
  }

  List<Marker> _buildRoomMarkers(List<CampusRoom> rooms) {
    return rooms.map((room) {
      final summary = _roomSummaries[room.id] ?? RoomSignalSummary(room: room);
      final cond = summary.condition;
      final rssiText = summary.averageRssi != null
          ? '${summary.averageRssi!.round()} dBm'
          : cond.label;

      return Marker(
        point: _toMapLatLng(room.centerX, room.centerY),
        width: room.isCorridor ? 96 : 136,
        height: 58,
        child: GestureDetector(
          onTap: () => _showRoomConditionsSheet(summary),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cond.color, width: 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  room.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: cond.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        rssiText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final rooms = CampusLayoutCatalog.roomsForFloor(_selectedFloor);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Floor Selector & Instructions Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.layers_outlined,
                size: 20,
                color: Color(0xFF2563EB),
              ),
              const SizedBox(width: 8),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedFloor,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                  items: CampusLayoutCatalog.floors
                      .map(
                        (f) => DropdownMenuItem(
                          value: f,
                          child: Text('CIIT • $f'),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedFloor = val;
                        _isLoading = true;
                      });
                      _refreshRoomSummaries();
                    }
                  },
                ),
              ),
              const Spacer(),
              const Text(
                'Tap any room to inspect or report',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),

        // Signal Legend Bar (SRS §3.3.1 Mobile Heat Map Viewer)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: const Color(0xFFF1F5F9),
          child: Wrap(
            spacing: 12,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              for (final cond in [
                SignalCondition.strong,
                SignalCondition.moderate,
                SignalCondition.weak,
                SignalCondition.deadZone,
                SignalCondition.noData,
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: cond.color,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${cond.label} (${cond.thresholdLabel})',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),

        // Interactive Floor Plan Map (`flutter_map` with `CrsSimple`)
        Expanded(
          flex: 6,
          child: Stack(
            children: [
              FlutterMap(
                options: MapOptions(
                  crs: const CrsSimple(),
                  initialCenter: const LatLng(40, 50),
                  initialZoom: 2.0,
                  minZoom: 1.0,
                  maxZoom: 4.0,
                  onTap: _handleMapTap,
                ),
                children: [
                  PolygonLayer(polygons: _buildFloorPolygons(rooms)),
                  MarkerLayer(markers: _buildRoomMarkers(rooms)),
                ],
              ),
              if (_isLoading)
                const Positioned(
                  top: 12,
                  right: 12,
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
        ),

        // Quick Room Cards Drawer below Map
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: const Text(
            'ROOMS ON THIS FLOOR (TAP FOR DETAILS / REPORT)',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              color: Color(0xFF64748B),
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: Container(
            color: Colors.white,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              itemCount: rooms.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final room = rooms[index];
                final summary =
                    _roomSummaries[room.id] ?? RoomSignalSummary(room: room);
                final cond = summary.condition;

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  leading: Container(
                    width: 14,
                    height: 36,
                    decoration: BoxDecoration(
                      color: cond.color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  title: Text(
                    room.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  subtitle: Text(
                    summary.averageRssi != null
                        ? 'Avg: ${summary.averageRssi!.toStringAsFixed(1)} dBm • ${summary.telemetrySampleCount} scans • ${summary.manualReportCount} reports'
                        : '${room.subtitle} • ${summary.manualReportCount} reports',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: cond.color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          cond.label,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: Color(0xFF94A3B8),
                      ),
                    ],
                  ),
                  onTap: () => _showRoomConditionsSheet(summary),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;

  const _MetricTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }
}
