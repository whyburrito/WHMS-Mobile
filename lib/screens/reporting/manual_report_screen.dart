import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/campus_room.dart';
import '../../models/manual_report.dart';
import '../../services/auth_service.dart';
import '../../services/local_db_helper.dart';
import '../../services/sync_service.dart';
import '../../services/theme_controller.dart';

/// Manual Community Reporting Screen.
///
/// Allows users to submit subjective feedback on network quality for a
/// specific room (either selected from dropdowns or pre-selected by tapping
/// a room on the Floor Plan Heat Map). Writes to the local device database
/// first and syncs in the background when connected.
class ManualReportScreen extends StatefulWidget {
  final CampusRoom? initialRoom;

  const ManualReportScreen({super.key, this.initialRoom});

  @override
  State<ManualReportScreen> createState() => _ManualReportScreenState();
}

class _ManualReportScreenState extends State<ManualReportScreen> {
  final _notesController = TextEditingController();

  late String _selectedFloor;
  late CampusRoom _selectedRoom;
  SignalCondition _selectedCondition = SignalCondition.weak;
  bool _isSaving = false;
  List<ManualReport> _recentReports = [];
  StreamSubscription<void>? _dbSub;

  @override
  void initState() {
    super.initState();
    final room = widget.initialRoom ?? CampusLayoutCatalog.defaultRoom;
    _selectedFloor = room.floor;
    _selectedRoom = room;
    CampusLayoutCatalog.instance.addListener(_onCatalogChanged);
    _loadRecentReports();
    _dbSub = LocalDbHelper.instance.onDatabaseChanged.listen((_) {
      _loadRecentReports();
    });
  }

  void _onCatalogChanged() {
    if (!mounted) return;
    final floors = CampusLayoutCatalog.floors;
    if (!floors.contains(_selectedFloor) && floors.isNotEmpty) {
      _selectedFloor = CampusLayoutCatalog.defaultRoom.floor;
    }
    final rooms = CampusLayoutCatalog.roomsForFloor(_selectedFloor);
    final match = rooms.where((r) => r.id == _selectedRoom.id).toList();
    setState(() {
      if (match.isNotEmpty) {
        _selectedRoom = match.first;
      } else if (rooms.isNotEmpty) {
        _selectedRoom = rooms.first;
      }
    });
  }

  @override
  void didUpdateWidget(covariant ManualReportScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRoom != null &&
        widget.initialRoom!.id != oldWidget.initialRoom?.id) {
      setState(() {
        _selectedFloor = widget.initialRoom!.floor;
        _selectedRoom = widget.initialRoom!;
      });
    }
  }

  Future<void> _loadRecentReports() async {
    final reports = await LocalDbHelper.instance.getAllManualReports(limit: 25);
    if (mounted) {
      setState(() => _recentReports = reports);
    }
  }

  @override
  void dispose() {
    CampusLayoutCatalog.instance.removeListener(_onCatalogChanged);
    _dbSub?.cancel();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submitReport(CampusRoom targetRoom) async {
    setState(() => _isSaving = true);

    try {
      final report = ManualReport(
        campus: targetRoom.campus,
        floor: targetRoom.floor,
        room: targetRoom.name,
        floorPlanId: targetRoom.floorPlanId,
        x: targetRoom.centerX,
        y: targetRoom.centerY,
        signalQuality: _selectedCondition.wireValue,
        notes: _notesController.text.trim(),
        timestamp: DateTime.now(),
        userId: AuthService.instance.userId,
        isSynced: false,
      );

      // 1. Offline-first write to local database
      await LocalDbHelper.instance.insertManualReport(report);

      // 2. Clear form notes
      _notesController.clear();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF15803D),
            content: Text(
              'Report Saved for ${targetRoom.name} (${_selectedCondition.reportLabel})',
            ),
          ),
        );
      }

      // 3. Request immediate background sync if online
      SyncService.instance.syncNow();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFB91C1C),
            content: Text('Failed to save report: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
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

    final ratingOptions = [
      SignalCondition.strong,
      SignalCondition.moderate,
      SignalCondition.weak,
      SignalCondition.deadZone,
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.rate_review_outlined,
                      size: 18,
                      color: c.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'SUBMIT ROOM WI-FI & SPEED REPORT',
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
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Saved directly to your device first so you can report issues even in dead zones.',
                  style: TextStyle(fontSize: 12, color: c.textMuted),
                ),
                const SizedBox(height: 16),

                // Location Selectors (Campus / Floor / Room)
                DropdownButtonFormField<String>(
                  key: ValueKey('rep-floor-$safeFloor'),
                  initialValue: safeFloor,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Campus Floor',
                    prefixIcon: Icon(Icons.layers_outlined),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: floors
                      .map(
                        (f) => DropdownMenuItem(
                          value: f,
                          child: Text(
                            'CIIT Interweave • $f',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      final newRooms = CampusLayoutCatalog.roomsForFloor(val);
                      setState(() {
                        _selectedFloor = val;
                        if (newRooms.isNotEmpty) {
                          _selectedRoom = newRooms.first;
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('rep-room-${safeRoom.id}'),
                  initialValue: safeRoom.id,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Room / Zone',
                    prefixIcon: Icon(Icons.meeting_room_outlined),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: roomsOnFloor
                      .map(
                        (r) => DropdownMenuItem(
                          value: r.id,
                          child: Text(
                            '${r.name} (${r.subtitle})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      final match = roomsOnFloor.firstWhere(
                        (r) => r.id == val,
                      );
                      setState(() => _selectedRoom = match);
                    }
                  },
                ),

                const SizedBox(height: 18),
                Text(
                  'PERCEIVED INTERNET SPEED & CONNECTION',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    color: c.textHeadingMuted,
                  ),
                ),
                const SizedBox(height: 8),

                // Quality Rating Selector Grid
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.5,
                  children: ratingOptions.map((cond) {
                    final selected = _selectedCondition == cond;
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => _selectedCondition = cond),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? cond.color.withValues(alpha: c.isDark ? 0.24 : 0.18)
                              : c.surfaceCardInset,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected ? cond.color : c.borderStrong,
                            width: selected ? 2.0 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: cond.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cond.reportLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    cond.reportSubtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: c.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),

                const SizedBox(height: 16),
                TextFormField(
                  controller: _notesController,
                  maxLines: 3,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    labelText: 'Additional Notes / Observations (Optional)',
                    hintText:
                        'e.g., Video calls freeze near back row, cannot authenticate to campus Wi-Fi...',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _isSaving ? null : () => _submitReport(safeRoom),
                  style: FilledButton.styleFrom(
                    backgroundColor: c.accent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_outlined),
                  label: Text(
                    'Submit Report for ${safeRoom.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 20),
        Text(
          'RECENT LOCAL REPORTS (${_recentReports.length})',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
            color: c.textHeadingMuted,
          ),
        ),
        const SizedBox(height: 8),
        if (_recentReports.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border),
            ),
            child: Text(
              'No manual community reports logged on this device yet.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: c.textMuted),
            ),
          )
        else
          ..._recentReports.map((rep) {
            final cond = SignalCondition.fromQualityString(rep.signalQuality);
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 36,
                    decoration: BoxDecoration(
                      color: cond.color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${rep.room} (${rep.floor}) • ${cond.reportLabel}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: c.textPrimary,
                          ),
                        ),
                        if (rep.notes != null && rep.notes!.trim().isNotEmpty)
                          Text(
                            rep.notes!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: c.textHeadingMuted,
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
                      color: rep.isSynced ? c.successBg : c.warningBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      rep.isSynced ? 'SYNCED' : 'PENDING',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: rep.isSynced ? c.successText : c.warningText,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}
