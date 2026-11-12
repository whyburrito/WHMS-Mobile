import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/campus_room.dart';
import '../../services/telemetry_session_manager.dart';
import '../../services/wifi_scanner_service.dart';

/// Automated Telemetry Session, Speed Test & Campus BSSID Scanner Screen
/// (`PB04` & `PB15` - SRS §3.1.1 & §3.3.1).
///
/// Enables the user to:
/// 1. Select the current Floor & Room on campus.
/// 2. Start or stop a 30-second automated Wi-Fi + Speed test session (or run a Quick Scan).
/// 3. View real-time session progress, live Download Speed (`Mbps`), Ping (`ms`),
///    Wi-Fi Link Speed (`Mbps`), connected SSID/BSSID, and a ranked list of
///    all detected access points sorted by strongest RSSI (`dBm`).
class TelemetrySessionScreen extends StatefulWidget {
  final CampusRoom? initialRoom;

  const TelemetrySessionScreen({super.key, this.initialRoom});

  @override
  State<TelemetrySessionScreen> createState() => _TelemetrySessionScreenState();
}

class _TelemetrySessionScreenState extends State<TelemetrySessionScreen> {
  final TelemetrySessionManager _sessionManager = TelemetrySessionManager();
  final WifiScannerService _scannerService = WifiScannerService();

  late String _selectedFloor;
  late CampusRoom _selectedRoom;
  bool _hasPermissions = false;
  bool _isQuickScanning = false;

  @override
  void initState() {
    super.initState();
    final room = widget.initialRoom ?? CampusLayoutCatalog.defaultRoom;
    _selectedFloor = room.floor;
    _selectedRoom = room;
    _checkPermissions();
  }

  @override
  void didUpdateWidget(covariant TelemetrySessionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRoom != null &&
        widget.initialRoom!.id != oldWidget.initialRoom?.id) {
      setState(() {
        _selectedFloor = widget.initialRoom!.floor;
        _selectedRoom = widget.initialRoom!;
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
  }

  @override
  void dispose() {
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
    final roomsOnFloor = CampusLayoutCatalog.roomsForFloor(_selectedFloor);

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

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 1. Permission Warning Banner (if not yet granted)
            if (!_hasPermissions)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      color: Color(0xFFD97706),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Android requires Fine Location & Wi-Fi permissions (with GPS turned ON) to read BSSID and RSSI.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF92400E),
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

            // 2. Target Room Selector Card
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.meeting_room_outlined,
                          size: 18,
                          color: Color(0xFF2563EB),
                        ),
                        SizedBox(width: 8),
                        Text(
                          '1. SELECT SURVEY LOCATION ON CAMPUS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            initialValue: _selectedFloor,
                            decoration: const InputDecoration(
                              labelText: 'Floor',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: CampusLayoutCatalog.floors
                                .map(
                                  (f) => DropdownMenuItem(
                                    value: f,
                                    child: Text(f),
                                  ),
                                )
                                .toList(),
                            onChanged: isRunning
                                ? null
                                : (val) {
                                    if (val != null) {
                                      final newRooms = CampusLayoutCatalog
                                          .roomsForFloor(val);
                                      setState(() {
                                        _selectedFloor = val;
                                        _selectedRoom = newRooms.first;
                                      });
                                    }
                                  },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            initialValue: _selectedRoom.id,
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
                                      setState(() => _selectedRoom = match);
                                    }
                                  },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Floor Plan ID: ${_selectedRoom.floorPlanId} • Anchor: (x: ${_selectedRoom.centerX.round()}, y: ${_selectedRoom.centerY.round()})',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // 3. Telemetry Session & Network Speed Test Card (PB04 & PB15)
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: isRunning
                      ? const Color(0xFF2563EB)
                      : const Color(0xFFE2E8F0),
                  width: isRunning ? 1.5 : 1.0,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.radar,
                              size: 18,
                              color: Color(0xFF2563EB),
                            ),
                            SizedBox(width: 8),
                            Text(
                              '2. RF TELEMETRY & SPEED TEST (PB04 / PB15)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                                color: Color(0xFF475569),
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (isRunning || state.isTestingSpeed)
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFF1F5F9),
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
                                  ? const Color(0xFF15803D)
                                  : const Color(0xFF475569),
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
                        backgroundColor: const Color(0xFFE2E8F0),
                        color: const Color(0xFF2563EB),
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

                    // Row 2: PB15 Live Speed & Latency Cards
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
                            subtitle: 'WifiInfo Link',
                            icon: Icons.settings_input_antenna,
                          ),
                        ),
                      ],
                    ),

                    if (state.statusMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        state.statusMessage!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                    if (state.errorMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          state.errorMessage!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: FilledButton.icon(
                            onPressed: () async {
                              if (isRunning) {
                                _sessionManager.stopSession();
                              } else {
                                await _sessionManager.startSession(
                                  room: _selectedRoom,
                                );
                                await _checkPermissions();
                              }
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: isRunning
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF2563EB),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            icon: Icon(
                              isRunning
                                  ? Icons.stop_circle_outlined
                                  : Icons.play_arrow,
                            ),
                            label: Text(
                              isRunning
                                  ? 'Stop Session Early'
                                  : 'Start 30s Session in ${_selectedRoom.name}',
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
                                      room: _selectedRoom,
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
                            label: const Text('Quick Scan'),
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
                Text(
                  'DETECTED ACCESS POINTS (${state.latestScanResults.length})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    color: Color(0xFF475569),
                  ),
                ),
                const Text(
                  'Sorted by Strongest RSSI',
                  style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (state.latestScanResults.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Column(
                  children: [
                    Icon(
                      Icons.wifi_find_outlined,
                      size: 36,
                      color: Color(0xFF94A3B8),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'No scan results yet in this session.',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Select the room you are standing in and tap "Start 30s Session" or "Quick Scan" to measure both RF signal (dBm) and internet throughput (Mbps).',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              )
            else
              ...List.generate(state.latestScanResults.length, (index) {
                final ap = state.latestScanResults[index];
                final cond = SignalCondition.fromRssi(ap.rssi.toDouble());
                final isStrongest = index == 0;

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isStrongest
                          ? const Color(0xFF2563EB)
                          : const Color(0xFFE2E8F0),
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
                            color: const Color(0xFFDBEAFE),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'STRONGEST AP IN ${state.targetRoom.toUpperCase()}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1D4ED8),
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
                              color: cond.color.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: cond.color),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '${ap.rssi}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const Text(
                                  'dBm',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFF475569),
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
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF1F5F9),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        _bandLabel(ap.frequency),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF475569),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Text(
                                      'BSSID: ${ap.bssid}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontFamily: 'monospace',
                                        color: Color(0xFF334155),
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
                                      child: const Icon(
                                        Icons.copy,
                                        size: 14,
                                        color: Color(0xFF2563EB),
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
    final borderCol = accentColor ?? const Color(0xFFE2E8F0);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: accentColor != null
            ? accentColor!.withValues(alpha: 0.08)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: const Color(0xFF64748B)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF64748B),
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
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
