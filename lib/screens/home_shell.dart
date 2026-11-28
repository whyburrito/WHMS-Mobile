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
  int _selectedIndex = 0;
  CampusRoom? _activeTargetRoom;
  int _autoScanRequestId = 0;

  @override
  void initState() {
    super.initState();
    CampusCatalogService.instance.startSync();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowFirstBootTutorial();
    });
  }

  Future<void> _maybeShowFirstBootTutorial() async {
    final seen = await LocalDbHelper.instance.getPreference(
      OnboardingGuideDialog.prefKeyHasSeenOnboarding,
    );
    if (!mounted || seen == '1') return;
    await OnboardingGuideDialog.show(context);
    final updated = await LocalDbHelper.instance.getPreference(
      OnboardingGuideDialog.prefKeyHasSeenOnboarding,
    );
    if (updated == null) {
      await LocalDbHelper.instance.setPreference(
        OnboardingGuideDialog.prefKeyHasSeenOnboarding,
        '1',
      );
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
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: c.textPrimary,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: c.border),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'CIIT WHMS',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: auth.isAdmin
                        ? c.successBg
                        : (auth.isOfflineFieldMode
                              ? c.warningBg
                              : c.accentSoftBg),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    auth.isAdmin
                        ? 'ADMIN'
                        : (auth.isOfflineFieldMode
                              ? 'OFFLINE FIELD'
                              : auth.userRole.toUpperCase()),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: auth.isAdmin
                          ? c.successText
                          : (auth.isOfflineFieldMode
                                ? c.warningText
                                : c.accentText),
                    ),
                  ),
                ),
              ],
            ),
            Text(
              auth.userEmail,
              style: TextStyle(fontSize: 11, color: c.textMuted),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Help for this screen',
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                OnboardingGuideDialog.showForTab(context, _selectedIndex),
            icon: const Icon(Icons.help_outline, size: 20),
          ),
          IconButton(
            tooltip: c.isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            visualDensity: VisualDensity.compact,
            onPressed: () => ThemeController.instance.toggle(),
            icon: Icon(
              c.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 20,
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
                  child: const Icon(Icons.cloud_queue, size: 21),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Sign Out',
            visualDensity: VisualDensity.compact,
            onPressed: () => AuthService.instance.signOut(),
            icon: const Icon(Icons.logout, size: 20),
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          MobileHeatMapScreen(
            onScanRoomRequested: _navigateToScanRoom,
            onReportRoomRequested: _navigateToReportRoom,
          ),
          TelemetrySessionScreen(
            initialRoom: _activeTargetRoom,
            autoStartRequestId: _autoScanRequestId,
          ),
          ManualReportScreen(initialRoom: _activeTargetRoom),
          const SyncStatusScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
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
    );
  }
}
