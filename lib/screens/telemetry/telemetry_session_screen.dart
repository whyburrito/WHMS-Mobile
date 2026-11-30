import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/campus_room.dart';
import '../../services/telemetry_session_manager.dart';
import '../../services/theme_controller.dart';
import '../../services/wifi_scanner_service.dart';

/// Automated Telemetry Session, Speed Test & Campus BSSID Scanner Screen.
///
/// Enables the user to:
/// 1. Auto-detect the floor & room from the strongest registered Access Point,
///    or override the Floor & Room manually (e.g., for hallways vs. inside rooms).
/// 2. Start or stop a 30-second automated Wi-Fi + Speed test session (or run a Quick Scan).
/// 3. View real-time session progress, live Download Speed (`Mbps`), Ping (`ms`),
///    Wi-Fi Link Speed (`Mbps`), connected SSID/BSSID, and a ranked list of
///    all detected access points sorted by strongest RSSI (`dBm`).
class TelemetrySessionScreen extends StatefulWidget {
  final CampusRoom? initialRoom;
  final int autoStartRequestId;
  final GlobalKey? autoApChipKey;
  final GlobalKey? scanButtonsKey;

  const TelemetrySessionScreen({
    super.key,
    this.initialRoom,
    this.autoStartRequestId = 0,
    this.autoApChipKey,
    this.scanButtonsKey,
  });

  @override
  State<TelemetrySessionScreen> createState() => _TelemetrySessionScreenState();
}

class _TelemetrySessionScreenState extends State<TelemetrySessionScreen> {
  final TelemetrySessionManager _sessionManager = TelemetrySessionManager();
  final WifiScannerService _scannerService = WifiScannerService();

  late String _selectedFloor;
  late CampusRoom _selectedRoom;
  bool _autoDetectLocation = true;
  RegisteredAccessPoint? _recognizedAp;
  bool _hasPermissions = false;
  bool _isQuickScanning = false;
  int _lastHandledAutoStartId = 0;
  StreamSubscription<TelemetrySessionState>? _sessionSub;

  @override
  void initState() {
    super.initState();
    if (widget.initialRoom != null) {
      _selectedFloor = widget.initialRoom!.floor;
      _selectedRoom = widget.initialRoom!;
      _autoDetectLocation = false;
    } else {
      final room = CampusLayoutCatalog.defaultRoom;
      _selectedFloor = room.floor;
      _selectedRoom = room;
      _autoDetectLocation = true;
    }

    CampusLayoutCatalog.instance.addListener(_onCatalogChanged);
    _sessionSub = _sessionManager.sessionStream.listen(_onSessionUpdate);
    _initScanner();
    if (widget.autoStartRequestId > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleAutoStartIfNeeded();
      });
    }
  }

  Future<void> _handleAutoStartIfNeeded() async {
    if (widget.autoStartRequestId <= 0 ||
        widget.autoStartRequestId == _lastHandledAutoStartId) {
      return;
    }
    _lastHandledAutoStartId = widget.autoStartRequestId;
    final targetRoom = widget.initialRoom ?? _selectedRoom;
    setState(() {
      _selectedFloor = targetRoom.floor;
      _selectedRoom = targetRoom;
      _autoDetectLocation = false;
    });
    if (_sessionManager.currentState.isActive) {
      _sessionManager.stopSession();
    }
    await _sessionManager.startSession(
      room: targetRoom,
      autoDetectRoom: false,
    );
    await _checkPermissions();
  }

  Future<void> _initScanner() async {
    await _checkPermissions();
    if (_hasPermissions && _autoDetectLocation) {
      await _detectFromCurrentAp();
    }
  }

  void _onCatalogChanged() {
    if (!mounted) return;
    final floors = CampusLayoutCatalog.floors;
    if (!floors.contains(_selectedFloor)) {
      _selectedFloor = CampusLayoutCatalog.defaultRoom.floor;
    }
    final rooms = CampusLayoutCatalog.roomsForFloor(_selectedFloor);
    final updatedMatch = rooms.where((r) => r.id == _selectedRoom.id).toList();
    setState(() {
      if (updatedMatch.isNotEmpty) {
        _selectedRoom = updatedMatch.first;
      } else if (rooms.isNotEmpty) {
        _selectedRoom = rooms.first;
      }
    });
  }

  void _onSessionUpdate(TelemetrySessionState state) {
    if (!mounted) return;
    if (state.matchedAccessPoint != null ||
        (_autoDetectLocation && state.targetRoom != _selectedRoom.name)) {
      setState(() {
        if (state.matchedAccessPoint != null) {
          _recognizedAp = state.matchedAccessPoint;
        }
        if (_autoDetectLocation) {
          final found = CampusLayoutCatalog.findRoom(
            floor: state.targetFloor,
            roomName: state.targetRoom,
          );
          if (found != null) {
            _selectedFloor = found.floor;
            _selectedRoom = found;
          }
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant TelemetrySessionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRoom != null &&
        widget.initialRoom!.id != oldWidget.initialRoom?.id) {
      setState(() {
        _selectedFloor = widget.initialRoom!.floor;
        _selectedRoom = widget.initialRoom!;
        _autoDetectLocation = false;
      });
    }
    if (widget.autoStartRequestId > 0 &&
        widget.autoStartRequestId != _lastHandledAutoStartId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleAutoStartIfNeeded();
      });
    }
  }

  Future<void> _checkPermissions() async {
    final granted = await _scannerService.hasPermissions();
    if (mounted) {
      setState(() => _hasPermissions = granted);
    }
  }

  Future<void> _requestPermissions() async {
    final granted = await _scannerService.requestPermissions();
    if (mounted) {
      setState(() => _hasPermissions = granted);
    }
    if (granted && _autoDetectLocation) {
      await _detectFromCurrentAp();
    }
  }

  Future<void> _detectFromCurrentAp() async {
    try {
      final info = await _scannerService.getCurrentWifiInfo();
      final nearby = _hasPermissions
          ? await _scannerService.getNearbyWifiAccessPoints()
          : const <WifiScanResult>[];
      final sortedNearby = List<WifiScanResult>.from(nearby)
        ..sort((a, b) => b.rssi.compareTo(a.rssi));
      final candidates = <String>[
        ...sortedNearby.map((e) => e.bssid),
        if (info?.bssid != null) info!.bssid,
      ];
      final match = CampusLayoutCatalog.matchBestAccessPoint(candidates);
      if (!mounted) return;
      if (match != null) {
        setState(() {
          _recognizedAp = match.ap;
          if (_autoDetectLocation && match.room != null) {
            _selectedFloor = match.room!.floor;
            _selectedRoom = match.room!;
          }
        });
      }
    } catch (_) {
      // Safe fallback when offline / permissions unavailable
    }
  }

  @override
  void dispose() {
    CampusLayoutCatalog.instance.removeListener(_onCatalogChanged);
    _sessionSub?.cancel();
    _sessionManager.dispose();
    super.dispose();
  }

  String _bandLabel(int freqMhz) {
    if (freqMhz >= 5925) return '6 GHz';
    if (freqMhz >= 4900) return '5 GHz';
    if (freqMhz >= 2400) return '2.4 GHz';
    return 'Wi-Fi';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final floors = CampusLayoutCatalog.floors;
    final safeFloor = floors.contains(_selectedFloor)
        ? _selectedFloor
        : floors.first;
    final roomsOnFloor = CampusLayoutCatalog.roomsForFloor(safeFloor);
    final safeRoom = roomsOnFloor.any((r) => r.id == _selectedRoom.id)
        ? roomsOnFloor.firstWhere((r) => r.id == _selectedRoom.id)
        : (roomsOnFloor.isNotEmpty
              ? roomsOnFloor.first
              : CampusLayoutCatalog.defaultRoom);

    return StreamBuilder<TelemetrySessionState>(
      stream: _sessionManager.sessionStream,
      initialData: _sessionManager.currentState,
      builder: (context, snapshot) {
        final state = snapshot.data ?? _sessionManager.currentState;
        final isRunning = state.isActive;
        final progress = isRunning
            ? (state.elapsed.inSeconds / 30.0).clamp(0.0, 1.0)
            : 0.0;
        final speedCond = SpeedCondition.fromMbps(state.latestDownloadMbps);
        final activeApBanner = state.matchedAccessPoint ?? _recognizedAp;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 1. Permission Warning Banner (if not yet granted)
            if (!_hasPermissions)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.warningBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      color: c.warningText,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Android requires Fine Location & Wi-Fi permissions (with GPS turned ON) to read BSSID and RSSI.',
                        style: TextStyle(
                          fontSize: 12,
                          color: c.warningBannerText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: _requestPermissions,
                      child: const Text('Grant'),
                    ),
                  ],
                ),
              ),

            // 2. Target Room Selector Card (Auto-detect AP + Quick Room Override)
            Card(
              elevation: 0,
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: c.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.meeting_room_outlined,
                          size: 18,
                          color: c.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '1. SURVEY LOCATION ON CAMPUS',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                              color: c.textHeadingMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          key: widget.autoApChipKey,
                          label: Text(
                            _autoDetectLocation ? 'Auto AP On' : 'Manual Room',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          avatar: Icon(
                            _autoDetectLocation
                                ? Icons.auto_awesome
                                : Icons.edit_location_alt_outlined,
                            size: 15,
                          ),
                          selected: _autoDetectLocation,
                          visualDensity: VisualDensity.compact,
                          onSelected: isRunning
                              ? null
                              : (selected) async {
                                  setState(() {
                                    _autoDetectLocation = selected;
                                  });
                                  if (selected) {
                                    await _detectFromCurrentAp();
                                  }
                                },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('scan-floor-$safeFloor'),
                            initialValue: safeFloor,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Floor',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: floors
                                .map(
                                  (f) => DropdownMenuItem(
                                    value: f,
                                    child: Text(
                                      f,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: isRunning
                                ? null
                                : (val) {
                                    if (val != null) {
                                      final newRooms =
                                          CampusLayoutCatalog.roomsForFloor(
                                            val,
                                          );
                                      setState(() {
                                        _autoDetectLocation = false;
                                        _selectedFloor = val;
                                        if (newRooms.isNotEmpty) {
                                          _selectedRoom = newRooms.first;
                                        }
                                      });
                                    }
                                  },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('scan-room-${safeRoom.id}'),
                            initialValue: safeRoom.id,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Room / Zone',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: roomsOnFloor
                                .map(
                                  (r) => DropdownMenuItem(
                                    value: r.id,
                                    child: Text(
                                      r.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: isRunning
                                ? null
                                : (val) {
                                    if (val != null) {
                                      final match = roomsOnFloor.firstWhere(
                                        (r) => r.id == val,
                                      );
                                      setState(() {
                                        _autoDetectLocation = false;
                                        _selectedRoom = match;
                                      });
                                    }
                                  },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (activeApBanner != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: c.accentBannerBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: c.accentBannerBorder),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.router_outlined,
                              size: 16,
                              color: c.accentText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _autoDetectLocation
                                    ? 'Recognized AP: ${activeApBanner.label} (${activeApBanner.floor})'
                                    : 'Nearest AP: ${activeApBanner.label} • Manual room override active',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: c.accentBannerText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Text(
                        _autoDetectLocation
                            ? '${safeRoom.campus} • Auto-detect will lock onto the strongest registered AP when scanning'
                            : '${safeRoom.campus} • Recording to ${safeRoom.name} ($safeFloor)',
                        style: TextStyle(
                          fontSize: 11,
                          color: c.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // 3. Telemetry Session & Network Speed Test Card
            Card(
              elevation: 0,
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: isRunning ? c.accent : c.border,
                  width: isRunning ? 1.5 : 1.0,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.radar,
                          size: 18,
                          color: c.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '2. WI-FI & SPEED DIAGNOSTICS',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                              color: c.textHeadingMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (isRunning || state.isTestingSpeed)
                                ? c.successBg
                                : c.surfaceSubtle,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            state.isTestingSpeed
                                ? 'SPEED TEST...'
                                : (isRunning ? 'SCANNING ACTIVE' : 'IDLE'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: (isRunning || state.isTestingSpeed)
                                  ? c.successText
                                  : c.textHeadingMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (isRunning) ...[
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                        backgroundColor: c.border,
                        color: c.accent,
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Row 1: Session Timer, Connected SSID, Samples Cached
                    Row(
                      children: [
                        Expanded(
                          child: _SessionStatBox(
                            label: 'Elapsed / Remaining',
                            value:
                                '${state.elapsed.inSeconds}s / ${state.remaining.inSeconds}s',
                            icon: Icons.timer_outlined,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _SessionStatBox(
                            label: 'Connected SSID',
                            value: state.connectedSsid ?? 'Not Connected',
                            icon: Icons.wifi,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _SessionStatBox(
                            label: 'Samples Cached',
                            value: '${state.totalSamplesCollected}',
                            icon: Icons.storage_outlined,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Row 2: Live Speed & Latency Cards
                    Row(
                      children: [
                        Expanded(
                          child: _SessionStatBox(
                            label: 'Download Speed',
                            value: state.latestDownloadMbps != null
                                ? '${state.latestDownloadMbps!.toStringAsFixed(1)} Mbps'
                                : 'Not tested',
                            subtitle: speedCond.label,
                            accentColor: state.latestDownloadMbps != null
                                ? speedCond.color
                                : null,
                            icon: Icons.speed,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _SessionStatBox(
                            label: 'Ping Latency',
                            value: state.latestLatencyMs != null
                                ? '${state.latestLatencyMs} ms'
                                : (state.latestDownloadMbps != null
                                      ? 'Offline'
                                      : 'Not tested'),
                            subtitle: state.latestLatencyMs != null
                                ? 'HTTP RTT'
                                : 'Timeout / None',
                            icon: Icons.network_ping,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _SessionStatBox(
                            label: 'PHY Link Speed',
                            value: state.connectedLinkSpeedMbps != null
                                ? '${state.connectedLinkSpeedMbps} Mbps'
                                : '—',
                            subtitle: 'Wi-Fi Link Rate',
                            icon: Icons.settings_input_antenna,
                          ),
                        ),
                      ],
                    ),

                    if (state.statusMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        state.statusMessage!,
                        style: TextStyle(
                          fontSize: 12,
                          color: c.textHeadingMuted,
                        ),
                      ),
                    ],
                    if (state.errorMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: c.dangerBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          state.errorMessage!,
                          style: TextStyle(
                            fontSize: 12,
                            color: c.dangerText,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      key: widget.scanButtonsKey,
                      children: [
                        Expanded(
                          flex: 3,
                          child: FilledButton.icon(
                            onPressed: () async {
                              if (isRunning) {
                                _sessionManager.stopSession();
                              } else {
                                await _sessionManager.startSession(
                                  room: safeRoom,
                                  autoDetectRoom: _autoDetectLocation,
                                );
                                await _checkPermissions();
                              }
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: isRunning
                                  ? const Color(0xFFDC2626)
                                  : c.accent,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            icon: Icon(
                              isRunning
                                  ? Icons.stop_circle_outlined
                                  : Icons.play_arrow,
                            ),
                            label: Text(
                              isRunning ? 'Stop Session Early' : 'Start 30s Scan',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: OutlinedButton.icon(
                            onPressed: (isRunning || _isQuickScanning)
                                ? null
                                : () async {
                                    setState(() => _isQuickScanning = true);
                                    await _sessionManager.performQuickScan(
                                      room: safeRoom,
                                      autoDetectRoom: _autoDetectLocation,
                                    );
                                    await _checkPermissions();
                                    if (mounted) {
                                      setState(() => _isQuickScanning = false);
                                    }
                                  },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            icon: _isQuickScanning
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.bolt, size: 18),
                            label: const Text(
                              'Quick Scan',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 4. Ranked Nearby Access Points (BSSID + RSSI Inspector)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'DETECTED ACCESS POINTS (${state.latestScanResults.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: c.textHeadingMuted,
                    ),
                  ),
                ),
                Text(
                  'Sorted by Strongest RSSI',
                  style: TextStyle(fontSize: 11, color: c.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (state.latestScanResults.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.wifi_find_outlined,
                      size: 36,
                      color: c.textMuted,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No scan results yet in this session.',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap "Start 30s Scan" or "Quick Scan" to detect nearby access points, measure internet speed, and auto-match your room.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                  ],
                ),
              )
            else
              ...List.generate(state.latestScanResults.length, (index) {
                final ap = state.latestScanResults[index];
                final cond = SignalCondition.fromRssi(ap.rssi.toDouble());
                final isStrongest = index == 0;
                final registeredAp = CampusLayoutCatalog.findAccessPointByBssid(
                  ap.bssid,
                );

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isStrongest ? c.accent : c.border,
                      width: isStrongest ? 1.5 : 1.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isStrongest)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: c.accentSoftBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'STRONGEST AP IN ${state.targetRoom.toUpperCase()}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: c.accentText,
                            ),
                          ),
                        ),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: cond.color.withValues(alpha: c.isDark ? 0.22 : 0.16),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: cond.color),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '${ap.rssi}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: c.textPrimary,
                                  ),
                                ),
                                Text(
                                  'dBm',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: c.textHeadingMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ap.ssid.isEmpty ? '<hidden>' : ap.ssid,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: c.textPrimary,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: c.surfaceSubtle,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        _bandLabel(ap.frequency),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: c.textHeadingMuted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (registeredAp != null) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    '${registeredAp.label} • ${registeredAp.room}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: c.accentText,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'BSSID: ${ap.bssid}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontFamily: 'monospace',
                                          color: c.textSecondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    InkWell(
                                      onTap: () {
                                        Clipboard.setData(
                                          ClipboardData(text: ap.bssid),
                                        );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Copied BSSID ${ap.bssid}',
                                            ),
                                            duration: const Duration(
                                              seconds: 2,
                                            ),
                                          ),
                                        );
                                      },
                                      child: Icon(
                                        Icons.copy,
                                        size: 14,
                                        color: c.accent,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}

class _SessionStatBox extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final Color? accentColor;
  final IconData icon;

  const _SessionStatBox({
    required this.label,
    required this.value,
    this.subtitle,
    this.accentColor,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final borderCol = accentColor ?? c.border;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: accentColor != null
            ? accentColor!.withValues(alpha: c.isDark ? 0.14 : 0.08)
            : c.surfaceCardInset,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: c.textMuted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: c.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: c.textPrimary,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: c.textHeadingMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
