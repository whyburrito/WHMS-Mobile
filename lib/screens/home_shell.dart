import 'package:flutter/material.dart';
import '../models/campus_room.dart';
import '../services/auth_service.dart';
import '../services/campus_catalog_service.dart';
import '../services/sync_service.dart';
import 'heatmap/mobile_heat_map_screen.dart';
import 'reporting/manual_report_screen.dart';
import 'sync/sync_status_screen.dart';
import 'telemetry/telemetry_session_screen.dart';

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

  @override
  void initState() {
    super.initState();
    CampusCatalogService.instance.startSync();
  }

  void _navigateToScanRoom(CampusRoom room) {
    setState(() {
      _activeTargetRoom = room;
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

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFE2E8F0)),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'CIIT WHMS',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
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
                        ? const Color(0xFFDCFCE7)
                        : (auth.isOfflineFieldMode
                              ? const Color(0xFFFEF3C7)
                              : const Color(0xFFDBEAFE)),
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
                          ? const Color(0xFF15803D)
                          : (auth.isOfflineFieldMode
                                ? const Color(0xFFB45309)
                                : const Color(0xFF1D4ED8)),
                    ),
                  ),
                ),
              ],
            ),
            Text(
              auth.userEmail,
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
        actions: [
          StreamBuilder<SyncStatusSnapshot>(
            stream: SyncService.instance.statusStream,
            initialData: SyncService.instance.currentStatus,
            builder: (context, snapshot) {
              final pending = snapshot.data?.totalPending ?? 0;
              return IconButton(
                tooltip: 'Pending Offline Records: $pending',
                onPressed: () => setState(() => _selectedIndex = 3),
                icon: Badge(
                  isLabelVisible: pending > 0,
                  label: Text('$pending'),
                  child: const Icon(Icons.cloud_queue, size: 22),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Sign Out',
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
          TelemetrySessionScreen(initialRoom: _activeTargetRoom),
          ManualReportScreen(initialRoom: _activeTargetRoom),
          const SyncStatusScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFDBEAFE),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map, color: Color(0xFF2563EB)),
            label: 'Floor Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.radar_outlined),
            selectedIcon: Icon(Icons.radar, color: Color(0xFF2563EB)),
            label: 'Wi-Fi Scan',
          ),
          NavigationDestination(
            icon: Icon(Icons.rate_review_outlined),
            selectedIcon: Icon(Icons.rate_review, color: Color(0xFF2563EB)),
            label: 'Report',
          ),
          NavigationDestination(
            icon: Icon(Icons.cloud_sync_outlined),
            selectedIcon: Icon(Icons.cloud_sync, color: Color(0xFF2563EB)),
            label: 'Sync Cache',
          ),
        ],
      ),
    );
  }
}
