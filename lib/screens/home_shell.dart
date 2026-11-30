import 'package:flutter/material.dart';
import '../models/campus_room.dart';
import '../services/auth_service.dart';
import '../services/campus_catalog_service.dart';
import '../services/local_db_helper.dart';
import '../services/sync_service.dart';
import '../services/theme_controller.dart';
import 'heatmap/mobile_heat_map_screen.dart';
import 'reporting/manual_report_screen.dart';
import 'sync/sync_status_screen.dart';
import 'telemetry/telemetry_session_screen.dart';
import 'widgets/onboarding_guide_dialog.dart';
import 'widgets/spotlight_tour_overlay.dart';

/// Primary mobile application shell with bottom navigation across all four
/// SRS §3.3.1 Mobile Application Interfaces:
/// 1. Floor Map (Mobile Heat Map Viewer & Room Inspector - PB07)
/// 2. Wi-Fi Scanner (Telemetry Session Page - PB04)
/// 3. Report Signal (Manual Reporting Page - PB05)
/// 4. Offline Sync (Sync Status Screen - PB10 & PB11)
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final GlobalKey _floorDropdownKey = GlobalKey();
  final GlobalKey _metricToggleKey = GlobalKey();
  final GlobalKey _legendPillKey = GlobalKey();
  final GlobalKey _roomsPillKey = GlobalKey();
  final GlobalKey _bottomNavKey = GlobalKey();
  final GlobalKey _scanAutoApKey = GlobalKey();
  final GlobalKey _scanButtonsKey = GlobalKey();

  int _selectedIndex = 0;
  CampusRoom? _activeTargetRoom;
  int _autoScanRequestId = 0;
  bool _checkingScanTour = false;

  @override
  void initState() {
    super.initState();
    CampusCatalogService.instance.startSync();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowFirstBootTutorial();
    });
  }

  List<SpotlightStep> _buildSpotlightSteps() {
    return [
      SpotlightStep(
        targetKey: _floorDropdownKey,
        title: 'Switch Floors',
        body: 'Pick any of the 8 CIIT Interweave floors here.',
      ),
      SpotlightStep(
        targetKey: _metricToggleKey,
        title: 'Signal vs. Speed',
        body: 'Compare raw Wi-Fi signal (dBm) with internet speed (Mbps).',
      ),
      SpotlightStep(
        targetKey: _legendPillKey,
        title: 'Legend & Time Filter',
        body: 'Check color meanings or filter by Today / Last 7 Days.',
      ),
      SpotlightStep(
        targetKey: _roomsPillKey,
        title: 'Rooms List',
        body: 'Tap any room or open this list to inspect stats and 1-tap scan.',
      ),
      SpotlightStep(
        targetKey: _bottomNavKey,
        title: 'Scan, Report & Sync',
        body: 'Run scans, report slow rooms, or check offline queued items here.',
      ),
    ];
  }

  List<SpotlightStep> _buildScanSpotlightSteps() {
    return [
      SpotlightStep(
        targetKey: _scanAutoApKey,
        title: 'Auto AP vs. Manual Room',
        body:
            'Auto AP detects your room from registered campus APs. Turn it off to pick a room or zone manually.',
      ),
      SpotlightStep(
        targetKey: _scanButtonsKey,
        title: '30s Scan vs. Quick Scan',
        body:
            '30s Scan logs continuous Wi-Fi + download speed. Quick Scan grabs a single instant reading.',
      ),
    ];
  }

  Future<void> _launchSpotlightTour() async {
    if (!mounted) return;
    if (_selectedIndex != 0) {
      setState(() => _selectedIndex = 0);
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    if (!mounted) return;
    await SpotlightTourOverlay.show(
      context,
      steps: _buildSpotlightSteps(),
    );
  }

  Future<void> _launchScanSpotlightTour() async {
    if (!mounted) return;
    if (_selectedIndex != 1) {
      setState(() => _selectedIndex = 1);
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    if (!mounted) return;
    await SpotlightTourOverlay.show(
      context,
      steps: _buildScanSpotlightSteps(),
      prefKey: OnboardingGuideDialog.prefKeyHasSeenScanTour,
      dontShowLabel: "Don't show again",
    );
  }

  Future<void> _maybeShowFirstBootTutorial() async {
    final seen = await LocalDbHelper.instance.getPreference(
      OnboardingGuideDialog.prefKeyHasSeenOnboarding,
    );
    if (!mounted || seen == '1') return;
    await _launchSpotlightTour();
  }

  Future<void> _maybeShowScanTutorial() async {
    if (_checkingScanTour) return;
    _checkingScanTour = true;
    try {
      final seen = await LocalDbHelper.instance.getPreference(
        OnboardingGuideDialog.prefKeyHasSeenScanTour,
      );
      if (!mounted || seen == '1' || _selectedIndex != 1) return;
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (!mounted || _selectedIndex != 1) return;
      await _launchScanSpotlightTour();
    } finally {
      _checkingScanTour = false;
    }
  }

  void _navigateToScanRoom(CampusRoom room) {
    setState(() {
      _activeTargetRoom = room;
      _autoScanRequestId++;
      _selectedIndex = 1;
    });
  }

  void _navigateToReportRoom(CampusRoom room) {
    setState(() {
      _activeTargetRoom = room;
      _selectedIndex = 2;
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    final c = AppColors.of(context);

    return Scaffold(
      backgroundColor: c.scaffoldBg,
      appBar: AppBar(
        backgroundColor: c.headerBg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.wifi_tethering,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'CIIT WHMS',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    auth.isAdmin
                        ? 'ADMIN'
                        : (auth.isOfflineFieldMode
                              ? 'OFFLINE FIELD'
                              : auth.userRole.toUpperCase()),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              auth.userEmail,
              style: TextStyle(
                fontSize: 11,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Help for this screen',
            visualDensity: VisualDensity.compact,
            onPressed: () => OnboardingGuideDialog.showForTab(
              context,
              _selectedIndex,
              onReplayTour: _selectedIndex == 1
                  ? _launchScanSpotlightTour
                  : _launchSpotlightTour,
            ),
            icon: const Icon(Icons.help_outline, size: 20, color: Colors.white),
          ),
          IconButton(
            tooltip: c.isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            visualDensity: VisualDensity.compact,
            onPressed: () => ThemeController.instance.toggle(),
            icon: Icon(
              c.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 20,
              color: Colors.white,
            ),
          ),
          StreamBuilder<SyncStatusSnapshot>(
            stream: SyncService.instance.statusStream,
            initialData: SyncService.instance.currentStatus,
            builder: (context, snapshot) {
              final pending = snapshot.data?.totalPending ?? 0;
              return IconButton(
                tooltip: 'Pending Offline Records: $pending',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _selectedIndex = 3),
                icon: Badge(
                  isLabelVisible: pending > 0,
                  label: Text('$pending'),
                  child: const Icon(
                    Icons.cloud_queue,
                    size: 21,
                    color: Colors.white,
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Sign Out',
            visualDensity: VisualDensity.compact,
            onPressed: () => AuthService.instance.signOut(),
            icon: const Icon(Icons.logout, size: 20, color: Colors.white),
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          MobileHeatMapScreen(
            floorDropdownKey: _floorDropdownKey,
            metricToggleKey: _metricToggleKey,
            legendPillKey: _legendPillKey,
            roomsPillKey: _roomsPillKey,
            onScanRoomRequested: _navigateToScanRoom,
            onReportRoomRequested: _navigateToReportRoom,
          ),
          TelemetrySessionScreen(
            initialRoom: _activeTargetRoom,
            autoStartRequestId: _autoScanRequestId,
            autoApChipKey: _scanAutoApKey,
            scanButtonsKey: _scanButtonsKey,
          ),
          ManualReportScreen(initialRoom: _activeTargetRoom),
          const SyncStatusScreen(),
        ],
      ),
      bottomNavigationBar: Container(
        key: _bottomNavKey,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (idx) {
            setState(() => _selectedIndex = idx);
            if (idx == 1) {
              _maybeShowScanTutorial();
            }
          },
          backgroundColor: c.surface,
          surfaceTintColor: Colors.transparent,
          indicatorColor: c.accentSoftBg,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map, color: c.accent),
              label: 'Floor Map',
            ),
            NavigationDestination(
              icon: const Icon(Icons.radar_outlined),
              selectedIcon: Icon(Icons.radar, color: c.accent),
              label: 'Wi-Fi Scan',
            ),
            NavigationDestination(
              icon: const Icon(Icons.rate_review_outlined),
              selectedIcon: Icon(Icons.rate_review, color: c.accent),
              label: 'Report',
            ),
            NavigationDestination(
              icon: const Icon(Icons.cloud_sync_outlined),
              selectedIcon: Icon(Icons.cloud_sync, color: c.accent),
              label: 'Sync Cache',
            ),
          ],
        ),
      ),
    );
  }
}
