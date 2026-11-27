import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../models/campus_room.dart';
import '../../models/manual_report.dart';
import '../../models/wifi_scan_record.dart';
import '../../services/local_db_helper.dart';
import '../../services/theme_controller.dart';

/// Mobile Heat Map Viewer & Interactive Room Inspector.
///
/// Renders the campus floor plan layout using `flutter_map` (`CrsSimple`),
/// shading each room according to either its RF Signal Strength (`dBm`) or
/// active Internet Throughput (`Mbps`), merged from Firestore and local SQLite,
/// plus live Access Point markers managed from `whms-web`.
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
  String _selectedFloor = CampusLayoutCatalog.defaultRoom.floor;
  HeatMapMetricMode _metricMode = HeatMapMetricMode.signalDbm;
  Map<String, RoomSignalSummary> _roomSummaries = {};
  bool _isLoading = true;

  List<WifiScanRecord> _cloudTelemetry = [];
  List<ManualReport> _cloudReports = [];

  StreamSubscription<void>? _dbSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _telemetrySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _reportsSub;

  // Simple cache for decoded floorPlan base64 images / SVG geometry
  String? _cachedFileUrlKey;
  Uint8List? _cachedRasterBytes;
  String? _cachedSvgText;
  String? _highlightedRoomId;
  final TransformationController _viewerController = TransformationController();

  @override
  void initState() {
    super.initState();
    CampusLayoutCatalog.instance.addListener(_onCatalogChanged);
    _dbSub = LocalDbHelper.instance.onDatabaseChanged.listen((_) {
      _refreshRoomSummaries();
    });
    _subscribeToCloudData();
    _refreshRoomSummaries();
  }

  @override
  void reassemble() {
    super.reassemble();
    // Clear cached parsed SVG geometry on hot reload so schema changes don't keep stale instances
    _cachedFileUrlKey = null;
    _cachedRasterBytes = null;
    _cachedSvgText = null;
  }

  void _onCatalogChanged() {
    if (!mounted) return;
    final floors = CampusLayoutCatalog.floors;
    if (!floors.contains(_selectedFloor) && floors.isNotEmpty) {
      _selectedFloor = floors.first;
    }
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
          .listen((snap) {
            _cloudReports = snap.docs
                .map((d) => ManualReport.fromFirestore(d.data(), docId: d.id))
                .toList();
            _refreshRoomSummaries();
          }, onError: (_) {});
    } catch (_) {
      // Safe fallback when offline
    }
  }

  Future<void> _refreshRoomSummaries() async {
    final floors = CampusLayoutCatalog.floors;
    final safeFloor = floors.contains(_selectedFloor)
        ? _selectedFloor
        : floors.first;
    final summaries = await LocalDbHelper.instance.buildRoomSummaries(
      floor: safeFloor,
      cloudTelemetry: _cloudTelemetry,
      cloudReports: _cloudReports,
    );
    if (mounted) {
      setState(() {
        _selectedFloor = safeFloor;
        _roomSummaries = summaries;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    CampusLayoutCatalog.instance.removeListener(_onCatalogChanged);
    _dbSub?.cancel();
    _telemetrySub?.cancel();
    _reportsSub?.cancel();
    _viewerController.dispose();
    super.dispose();
  }

  Color _activeColorForSummary(RoomSignalSummary summary) {
    if (_metricMode == HeatMapMetricMode.speedMbps) {
      return summary.speedCondition.color;
    }
    return summary.condition.color;
  }

  bool _isNoDataForSummary(RoomSignalSummary summary) {
    if (_metricMode == HeatMapMetricMode.speedMbps) {
      return summary.speedCondition == SpeedCondition.noData;
    }
    return summary.condition == SignalCondition.noData;
  }

  /// Decode the floor plan `fileUrl` from Firestore once per change so the
  /// original SVG (or raster image) can be rendered exactly as uploaded.
  void _syncCachedFloorPlanMedia(CampusFloorPlan? floorPlan) {
    final key = 'v4|${floorPlan?.floorPlanId}|${floorPlan?.fileUrl ?? ''}';
    if (_cachedFileUrlKey == key) return;

    _cachedFileUrlKey = key;
    _cachedRasterBytes = null;
    _cachedSvgText = null;

    final fileUrl = floorPlan?.fileUrl?.trim();
    if (fileUrl == null || !fileUrl.startsWith('data:image/')) return;

    try {
      final commaIdx = fileUrl.indexOf(',');
      if (commaIdx == -1) return;
      final meta = fileUrl.substring(0, commaIdx).toLowerCase();
      final body = fileUrl.substring(commaIdx + 1).trim();
      final isBase64 = meta.contains(';base64');
      if (meta.startsWith('data:image/svg+xml')) {
        _cachedSvgText = isBase64
            ? utf8.decode(base64Decode(body), allowMalformed: true)
            : Uri.decodeComponent(body);
      } else if (isBase64) {
        _cachedRasterBytes = base64Decode(body);
      }
    } catch (_) {
      // Malformed data URL: fall back to zone outlines
    }
  }

  /// Base floor plan layer drawn in the shared floor plan coordinate space.
  Widget? _buildBaseFloorPlan(CampusFloorPlan? floorPlan) {
    Widget unavailable(BuildContext _, Object _, StackTrace? _) =>
        const SizedBox.shrink();

    if (_cachedSvgText != null) {
      return SvgPicture.string(
        _cachedSvgText!,
        fit: BoxFit.contain,
        errorBuilder: unavailable,
      );
    }
    if (_cachedRasterBytes != null) {
      return Image.memory(
        _cachedRasterBytes!,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: unavailable,
      );
    }
    final fileUrl = floorPlan?.fileUrl?.trim() ?? '';
    if (fileUrl.startsWith('http://') || fileUrl.startsWith('https://')) {
      final isSvg =
          Uri.tryParse(fileUrl)?.path.toLowerCase().endsWith('.svg') ?? false;
      if (isSvg) {
        return SvgPicture.network(
          fileUrl,
          fit: BoxFit.contain,
          errorBuilder: unavailable,
        );
      }
      return Image.network(
        fileUrl,
        fit: BoxFit.contain,
        errorBuilder: unavailable,
      );
    }
    if (floorPlan != null) {
      return SvgPicture.asset(
        floorPlan.bundledAssetPath,
        fit: BoxFit.contain,
        errorBuilder: unavailable,
      );
    }
    return null;
  }

  void _handleCanvasTap(Offset local, List<CampusRoom> rooms) {
    // Prefer the smallest zone containing the tap (rooms over corridors)
    CampusRoom? hit;
    for (final room in rooms) {
      if (!room.containsPoint(local.dx, local.dy)) continue;
      if (hit == null || room.width * room.height < hit.width * hit.height) {
        hit = room;
      }
    }
    if (hit == null) return;
    final summary = _roomSummaries[hit.id] ?? RoomSignalSummary(room: hit);
    setState(() => _highlightedRoomId = hit!.id);
    _showRoomConditionsSheet(summary);
  }

  Widget _buildFloorPlanCanvas(
    CampusFloorPlan? floorPlan,
    List<CampusRoom> rooms,
  ) {
    final floorW = floorPlan?.width ?? CampusLayoutCatalog.floorPlanWidth;
    final floorH = floorPlan?.height ?? CampusLayoutCatalog.floorPlanHeight;
    final basePlan = _buildBaseFloorPlan(floorPlan);

    final tints = <_RoomTint>[
      for (final room in rooms)
        () {
          final summary =
              _roomSummaries[room.id] ?? RoomSignalSummary(room: room);
          return _RoomTint(
            room: room,
            color: _isNoDataForSummary(summary)
                ? null
                : _activeColorForSummary(summary),
          );
        }(),
    ];

    final c = AppColors.of(context);

    return Container(
      color: c.surfaceSubtle,
      child: InteractiveViewer(
        // Pan + pinch-zoom only: InteractiveViewer never rotates the content
        transformationController: _viewerController,
        minScale: 1.0,
        maxScale: 6.0,
        boundaryMargin: const EdgeInsets.all(60),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FittedBox(
              fit: BoxFit.contain,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _handleCanvasTap(d.localPosition, rooms),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: floorW,
                    height: floorH,
                    child: Stack(
                      children: [
                        // Keep the floor plan paper canvas crisp white so dark SVG walls & room labels remain legible in Dark Mode
                        const Positioned.fill(
                          child: ColoredBox(color: Colors.white),
                        ),
                        if (basePlan != null) Positioned.fill(child: basePlan),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _RoomHeatPainter(
                                tints: tints,
                                highlightedRoomId: _highlightedRoomId,
                                drawOutlines: basePlan == null,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showRoomConditionsSheet(RoomSignalSummary summary) {
    final room = summary.room;
    final signalCond = summary.condition;
    final speedCond = summary.speedCondition;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final c = AppColors.of(ctx);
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
                      color: c.borderStrong,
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
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${room.floor} • ${room.subtitle}',
                            style: TextStyle(
                              fontSize: 13,
                              color: c.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _ConditionPill(
                          label: 'RF: ${signalCond.label}',
                          color: signalCond.color,
                        ),
                        const SizedBox(height: 4),
                        _ConditionPill(
                          label: 'NET: ${speedCond.label}',
                          color: speedCond.color,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // RF Signal Telemetry Section
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.surfaceCardInset,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RF SIGNAL TELEMETRY (dBm) & BSSID',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.6,
                          color: c.textMuted,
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
                        const Divider(height: 18),
                        Row(
                          children: [
                            Icon(
                              Icons.router_outlined,
                              size: 18,
                              color: c.accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Strongest AP: ${CampusLayoutCatalog.findAccessPointByBssid(summary.strongestBssid)?.label ?? summary.strongestSsid ?? "Unregistered AP"}'
                                '${summary.strongestRssi != null ? " (${summary.strongestRssi} dBm)" : ""}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: c.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Network Speed & Latency Section
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.surfaceCardInset,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'INTERNET SPEED & LATENCY',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.6,
                          color: c.textMuted,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _MetricTile(
                              label: 'Avg Download',
                              value: summary.averageDownloadMbps != null
                                  ? '${summary.averageDownloadMbps!.toStringAsFixed(1)} Mbps'
                                  : 'Not tested',
                            ),
                          ),
                          Expanded(
                            child: _MetricTile(
                              label: 'Avg Ping RTT',
                              value: summary.averageLatencyMs != null
                                  ? '${summary.averageLatencyMs} ms'
                                  : (summary.averageDownloadMbps != null
                                        ? 'Timeout'
                                        : 'Not tested'),
                            ),
                          ),
                          Expanded(
                            child: _MetricTile(
                              label: 'PHY Link Speed',
                              value: summary.averageLinkSpeedMbps != null
                                  ? '${summary.averageLinkSpeedMbps} Mbps'
                                  : '—',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Manual Community Reports Section
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.surfaceCardInset,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'COMMUNITY REPORTS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.6,
                          color: c.textMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        summary.manualReportCount > 0
                            ? '${summary.manualReportCount} report(s) • Latest: ${SignalCondition.fromQualityString(summary.latestManualQuality).reportLabel}'
                            : 'No manual reports submitted for this room yet.',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                      if (summary.latestManualNotes != null &&
                          summary.latestManualNotes!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '"${summary.latestManualNotes}"',
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: c.textHeadingMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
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
                          backgroundColor: c.accent,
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

  Widget _buildLegendBar(AppColors c) {
    if (_metricMode == HeatMapMetricMode.speedMbps) {
      return Wrap(
        spacing: 12,
        runSpacing: 4,
        alignment: WrapAlignment.center,
        children: [
          for (final cond in [
            SpeedCondition.fast,
            SpeedCondition.moderate,
            SpeedCondition.slow,
            SpeedCondition.noThroughput,
            SpeedCondition.noData,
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
                  style: TextStyle(
                    fontSize: 11,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
        ],
      );
    }

    return Wrap(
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
                style: TextStyle(fontSize: 11, color: c.textSecondary),
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final floors = CampusLayoutCatalog.floors;
    final safeFloor = floors.contains(_selectedFloor)
        ? _selectedFloor
        : floors.first;
    final activeFloorPlan = CampusLayoutCatalog.floorPlanForFloor(safeFloor);
    _syncCachedFloorPlanMedia(activeFloorPlan);

    final rooms = CampusLayoutCatalog.roomsForFloor(safeFloor);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Floor Selector & Dual-Metric Layer Toggle (Overflow-Safe)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.layers_outlined,
                size: 18,
                color: c.accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: safeFloor,
                    isExpanded: true,
                    dropdownColor: c.surface,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: c.textPrimary,
                    ),
                    items: floors
                        .map(
                          (f) => DropdownMenuItem(
                            value: f,
                            child: Text(
                              'CIIT • $f',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedFloor = val;
                          _isLoading = true;
                          _highlightedRoomId = null;
                          _viewerController.value = Matrix4.identity();
                        });
                        _refreshRoomSummaries();
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SegmentedButton<HeatMapMetricMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: HeatMapMetricMode.signalDbm,
                    label: Text('Signal (dBm)'),
                    icon: Icon(Icons.wifi, size: 14),
                  ),
                  ButtonSegment(
                    value: HeatMapMetricMode.speedMbps,
                    label: Text('Speed (Mbps)'),
                    icon: Icon(Icons.speed, size: 14),
                  ),
                ],
                selected: {_metricMode},
                onSelectionChanged: (selection) {
                  setState(() => _metricMode = selection.first);
                },
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                  ),
                  textStyle: WidgetStatePropertyAll(
                    TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Dynamic Legend Bar (Signal dBm or Speed Mbps)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: c.surfaceSubtle,
          child: _buildLegendBar(c),
        ),

        // Interactive Floor Plan (real Firestore SVG + per-room heat tint)
        Expanded(
          flex: 6,
          child: Stack(
            children: [
              Positioned.fill(
                child: _buildFloorPlanCanvas(activeFloorPlan, rooms),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: Material(
                  color: c.surface,
                  shape: CircleBorder(side: BorderSide(color: c.border)),
                  elevation: 2,
                  child: IconButton(
                    tooltip: 'Reset view',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.center_focus_strong,
                      size: 20,
                      color: c.textPrimary,
                    ),
                    onPressed: () =>
                        _viewerController.value = Matrix4.identity(),
                  ),
                ),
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
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(top: BorderSide(color: c.border)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Text(
            'ROOMS ON THIS FLOOR (${rooms.length})',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              color: c.textMuted,
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: Container(
            color: c.surface,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              itemCount: rooms.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: c.border),
              itemBuilder: (context, index) {
                final room = rooms[index];
                final summary =
                    _roomSummaries[room.id] ?? RoomSignalSummary(room: room);
                final activeColor = _activeColorForSummary(summary);
                final rssiPart = summary.averageRssi != null
                    ? '${summary.averageRssi!.toStringAsFixed(0)} dBm'
                    : 'No dBm';
                final speedPart = summary.averageDownloadMbps != null
                    ? '${summary.averageDownloadMbps!.toStringAsFixed(1)} Mbps'
                    : 'No Mbps';
                final pingPart = summary.averageLatencyMs != null
                    ? ' (${summary.averageLatencyMs}ms)'
                    : '';

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  leading: Container(
                    width: 14,
                    height: 36,
                    decoration: BoxDecoration(
                      color: activeColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  title: Text(
                    room.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    summary.telemetrySampleCount > 0
                        ? '$rssiPart • $speedPart$pingPart • ${summary.telemetrySampleCount} scans'
                        : '${room.subtitle} • ${summary.manualReportCount} reports',
                    style: TextStyle(
                      fontSize: 12,
                      color: c.textMuted,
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
                          color: activeColor.withValues(alpha: c.isDark ? 0.22 : 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _metricMode == HeatMapMetricMode.speedMbps
                              ? summary.speedCondition.label
                              : summary.condition.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: c.textMuted,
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

class _RoomTint {
  final CampusRoom room;

  /// `null` when the room has no measured data (left clear on the map).
  final Color? color;

  const _RoomTint({required this.room, required this.color});
}

/// Paints a soft per-room heat tint from real scan aggregates on top of the
/// uploaded floor plan. Rooms without data stay transparent.
class _RoomHeatPainter extends CustomPainter {
  final List<_RoomTint> tints;
  final String? highlightedRoomId;
  final bool drawOutlines;

  _RoomHeatPainter({
    required this.tints,
    required this.highlightedRoomId,
    required this.drawOutlines,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final tint in tints) {
      final room = tint.room;
      final rect = Rect.fromLTWH(room.left, room.top, room.width, room.height);
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4));
      final color = tint.color;

      if (color != null) {
        final peak = room.isCorridor ? 0.36 : 0.44;
        final edge = room.isCorridor ? 0.24 : 0.30;
        final fill = Paint()
          ..shader = RadialGradient(
            radius: 1.15,
            colors: [
              color.withValues(alpha: peak),
              color.withValues(alpha: edge),
            ],
          ).createShader(rect);
        canvas.drawRRect(rrect, fill);
      }

      final isHighlighted = room.id == highlightedRoomId;
      if (isHighlighted || color != null || drawOutlines) {
        final stroke = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isHighlighted ? 4 : (color != null ? 1.75 : 1.5)
          ..color = isHighlighted
              ? const Color(0xFF2563EB)
              : (color != null
                    ? color.withValues(alpha: 0.78)
                    : const Color(0xFF94A3B8));
        canvas.drawRRect(rrect, stroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RoomHeatPainter old) =>
      old.tints != tints ||
      old.highlightedRoomId != highlightedRoomId ||
      old.drawOutlines != drawOutlines;
}

class _ConditionPill extends StatelessWidget {
  final String label;
  final Color color;

  const _ConditionPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: c.isDark ? 0.22 : 0.16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;

  const _MetricTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: c.textMuted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: c.textPrimary,
          ),
        ),
      ],
    );
  }
}
