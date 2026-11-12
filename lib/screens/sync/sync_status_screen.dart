import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/wifi_scan_record.dart';
import '../../services/local_db_helper.dart';
import '../../services/sync_service.dart';

/// Offline Cache & Synchronization Status Screen (PB10 & PB11 - SRS §3.1.3, §3.3.1).
///
/// Displays the state of the local SQLite cache, pending upload counts for
/// both telemetry and manual community reports, network connectivity status,
/// and a manual "Sync Now" trigger.
class SyncStatusScreen extends StatefulWidget {
  const SyncStatusScreen({super.key});

  @override
  State<SyncStatusScreen> createState() => _SyncStatusScreenState();
}

class _SyncStatusScreenState extends State<SyncStatusScreen> {
  List<WifiScanRecord> _recentScans = [];
  StreamSubscription<void>? _dbSub;

  @override
  void initState() {
    super.initState();
    _loadRecentScans();
    SyncService.instance.refreshCounts();
    _dbSub = LocalDbHelper.instance.onDatabaseChanged.listen((_) {
      _loadRecentScans();
    });
  }

  Future<void> _loadRecentScans() async {
    final records = await LocalDbHelper.instance.getAllRecords(limit: 40);
    if (mounted) {
      setState(() => _recentScans = records);
    }
  }

  @override
  void dispose() {
    _dbSub?.cancel();
    super.dispose();
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SyncStatusSnapshot>(
      stream: SyncService.instance.statusStream,
      initialData: SyncService.instance.currentStatus,
      builder: (context, snapshot) {
        final status = snapshot.data ?? SyncService.instance.currentStatus;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 1. Connectivity & Sync Engine Header Card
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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.cloud_sync_outlined,
                              size: 20,
                              color: Color(0xFF2563EB),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'OFFLINE-FIRST SYNC ENGINE',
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
                            color: status.isOnline
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                status.isOnline ? Icons.wifi : Icons.wifi_off,
                                size: 13,
                                color: status.isOnline
                                    ? const Color(0xFF15803D)
                                    : const Color(0xFFB91C1C),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                status.isOnline ? 'ONLINE' : 'OFFLINE CACHE',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: status.isOnline
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFFB91C1C),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _QueueStatCard(
                            label: 'Pending Telemetry',
                            count: status.pendingTelemetryCount,
                            subtitle:
                                '${status.totalTelemetryCount} total in SQLite',
                            highlight: status.pendingTelemetryCount > 0,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _QueueStatCard(
                            label: 'Pending Reports',
                            count: status.pendingReportsCount,
                            subtitle:
                                '${status.totalReportsCount} total in SQLite',
                            highlight: status.pendingReportsCount > 0,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          status.lastSyncedAt != null
                              ? 'Last synced at ${_formatTime(status.lastSyncedAt!)} (${status.syncedThisSession} uploaded)'
                              : 'Waiting for first cloud sync cycle',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        if (status.isSyncing)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    if (status.lastError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        status.lastError!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: status.isSyncing
                          ? null
                          : () => SyncService.instance.syncNow(),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.sync),
                      label: Text(
                        status.isSyncing
                            ? 'Synchronizing Batches to Firestore...'
                            : 'Sync Now (${status.totalPending} Pending)',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'SQLITE TELEMETRY LOG (${_recentScans.length} RECENT)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    color: Color(0xFF475569),
                  ),
                ),
                const Text(
                  'Target collection: telemetry',
                  style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (_recentScans.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Text(
                  'No telemetry records cached yet. Run a scan in the Wi-Fi Scanner tab to populate the local SQLite database.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
              )
            else
              ..._recentScans.map((rec) {
                final speedLabel = rec.downloadMbps != null
                    ? ' • ${rec.downloadMbps!.toStringAsFixed(1)} Mbps'
                    : '';
                final pingLabel = rec.latencyMs != null
                    ? ' (${rec.latencyMs} ms)'
                    : '';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${rec.rssi} dBm',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${rec.room} (${rec.floor}) • ${rec.ssid}$speedLabel$pingLabel',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              'BSSID: ${rec.bssid} • ${_formatTime(rec.timestamp)}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontFamily: 'monospace',
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: rec.isSynced
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          rec.isSynced ? 'SYNCED' : 'PENDING',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: rec.isSynced
                                ? const Color(0xFF15803D)
                                : const Color(0xFFB45309),
                          ),
                        ),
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

class _QueueStatCard extends StatelessWidget {
  final String label;
  final int count;
  final String subtitle;
  final bool highlight;

  const _QueueStatCard({
    required this.label,
    required this.count,
    required this.subtitle,
    required this.highlight,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight ? const Color(0xFFF59E0B) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$count',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}
