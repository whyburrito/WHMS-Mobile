import 'package:flutter/material.dart';
import '../../models/campus_room.dart';
import '../../services/local_db_helper.dart';
import '../../services/theme_controller.dart';

/// Interactive spotlight-style 4-step walkthrough shown on first boot
/// (with dimmed backdrop + "Skip / Don't show again"), plus context-aware
/// per-tab help sheets opened from the `?` button in `HomeShell`.
class OnboardingGuideDialog extends StatefulWidget {
  const OnboardingGuideDialog({super.key});

  static const String prefKeyHasSeenOnboarding = 'has_seen_onboarding';

  /// Opens the full 4-step spotlight walkthrough.
  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (_) => const OnboardingGuideDialog(),
    );
  }

  /// Opens context-aware help tailored to the currently active bottom tab.
  static Future<void> showForTab(BuildContext context, int tabIndex) {
    final c = AppColors.of(context);
    final info = _tabHelpData(tabIndex);

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final sc = AppColors.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: sc.borderStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: sc.accentSoftBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(info.icon, size: 22, color: sc.accent),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            info.badge,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.6,
                              color: sc.accentText,
                            ),
                          ),
                          Text(
                            info.title,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: sc.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: sc.surfaceCardInset,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: sc.border),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < info.items.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              info.items[i].$1,
                              size: 18,
                              color: sc.accent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    info.items[i].$2,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: sc.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    info.items[i].$3,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.35,
                                      color: sc.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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
                          OnboardingGuideDialog.show(context);
                        },
                        icon: const Icon(Icons.slideshow_outlined, size: 18),
                        label: const Text('Replay 4-Step Tour'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        style: FilledButton.styleFrom(
                          backgroundColor: sc.accent,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: const Text('Got It'),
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

  static _TabHelpInfo _tabHelpData(int tabIndex) {
    switch (tabIndex) {
      case 1:
        return const _TabHelpInfo(
          badge: 'HELP • WI-FI SCAN TAB',
          title: 'How Scanning Works',
          icon: Icons.radar,
          items: [
            (
              Icons.auto_awesome,
              'Auto AP On vs. Manual Room',
              'Auto AP On detects which registered CIIT room you are in from nearby AP signals (tagged AUTO AP). Turn it off to pick a room manually for dead zones or hallways (tagged MANUAL).',
            ),
            (
              Icons.timer_outlined,
              'Start 30s Scan vs. Quick Scan',
              '30s Scan runs continuous AP sampling plus a full speed & ping test. Quick Scan grabs a single instant reading when you are in a hurry.',
            ),
            (
              Icons.router_outlined,
              'Registered Campus APs Only',
              'The live list shows all nearby Wi-Fi signals, while saved heat map data keeps only registered campus BSSIDs so outside hotspots never skew room averages.',
            ),
          ],
        );
      case 2:
        return const _TabHelpInfo(
          badge: 'HELP • REPORT TAB',
          title: 'Submitting Speed & Issue Reports',
          icon: Icons.rate_review_outlined,
          items: [
            (
              Icons.speed,
              'Plain-Language Connection Ratings',
              'Pick Fast / Smooth, Moderate / Usable, Slow / Laggy, or No Internet / Dead Zone based on how your connection actually feels in the room.',
            ),
            (
              Icons.offline_pin_outlined,
              'Works Even Without Wi-Fi',
              'Reports are stored on your device first and sync automatically to IT once internet connectivity returns.',
            ),
          ],
        );
      case 3:
        return const _TabHelpInfo(
          badge: 'HELP • SYNC CACHE TAB',
          title: 'Offline Storage & Auto-Sync',
          icon: Icons.cloud_sync_outlined,
          items: [
            (
              Icons.cloud_done_outlined,
              'Pending vs. Synced Records',
              'Any scans or reports collected offline stay queued here as PENDING and upload automatically once you reconnect.',
            ),
            (
              Icons.sync,
              'AUTO AP vs. MANUAL Labels',
              'Each saved scan shows whether its location came from Auto AP recognition or manual room selection.',
            ),
          ],
        );
      case 0:
      default:
        return const _TabHelpInfo(
          badge: 'HELP • FLOOR MAP TAB',
          title: 'Reading the Campus Heat Map',
          icon: Icons.map_outlined,
          items: [
            (
              Icons.swap_horiz,
              'Signal (dBm) vs. Speed (Mbps)',
              'Use the top switch to compare raw Wi-Fi signal strength against real measured internet download speed.',
            ),
            (
              Icons.info_outline,
              'Legend & Time Filter (ⓘ Button)',
              'Tap the Legend button at the top-right of the map to see exact color thresholds or filter by All Time, Last 7 Days, or Today.',
            ),
            (
              Icons.touch_app_outlined,
              'Inspect Rooms & 1-Tap Auto-Scan',
              'Tap any room on the map (or tap Rooms at the bottom) to view Signal & Speed details, or tap Scan Room to start scanning immediately.',
            ),
          ],
        );
    }
  }

  @override
  State<OnboardingGuideDialog> createState() => _OnboardingGuideDialogState();
}

class _TabHelpInfo {
  final String badge;
  final String title;
  final IconData icon;
  final List<(IconData, String, String)> items;

  const _TabHelpInfo({
    required this.badge,
    required this.title,
    required this.icon,
    required this.items,
  });
}

class _OnboardingGuideDialogState extends State<OnboardingGuideDialog> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;
  bool _dontShowAgain = true;

  static const int _totalPages = 4;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finishGuide() async {
    await LocalDbHelper.instance.setPreference(
      OnboardingGuideDialog.prefKeyHasSeenOnboarding,
      _dontShowAgain ? '1' : '0',
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _goNext() {
    if (_pageIndex < _totalPages - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finishGuide();
    }
  }

  void _goBack() {
    if (_pageIndex > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Dialog(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.accent, width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top bar: step badge + Skip
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: c.accentSoftBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'QUICK TOUR • ${_pageIndex + 1} OF $_totalPages',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                        color: c.accentText,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _finishGuide,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: c.textMuted,
                    ),
                    child: const Text('Skip'),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Swipeable spotlight slides
              SizedBox(
                height: 318,
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (idx) => setState(() => _pageIndex = idx),
                  children: [
                    _buildFloorSwitcherSlide(c),
                    _buildMapOverlaySlide(c),
                    _buildScanReportSlide(c),
                    _buildOfflineHelpSlide(c),
                  ],
                ),
              ),

              const SizedBox(height: 8),

              // Progress dots
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_totalPages, (idx) {
                  final active = idx == _pageIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: active ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: active ? c.accent : c.borderStrong,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 10),

              // Explicit "Don't show again on startup" preference toggle
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _dontShowAgain = !_dontShowAgain),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _dontShowAgain,
                          onChanged: (v) =>
                              setState(() => _dontShowAgain = v ?? true),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        "Don't show automatically on startup",
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Bottom navigation buttons
              Row(
                children: [
                  if (_pageIndex > 0)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _goBack,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: const Text('Back'),
                      ),
                    ),
                  if (_pageIndex > 0) const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _goNext,
                      style: FilledButton.styleFrom(
                        backgroundColor: c.accent,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: Text(
                        _pageIndex == _totalPages - 1 ? 'Get Started' : 'Next',
                        style: const TextStyle(fontWeight: FontWeight.w600),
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
  }

  Widget _buildSlideShell(
    AppColors c, {
    required String spotlightTarget,
    required IconData icon,
    required String title,
    required String description,
    required Widget visual,
  }) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: c.accentBannerBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.accentBannerBorder),
              ),
              child: Text(
                spotlightTarget,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.4,
                  color: c.accentBannerText,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: c.accentSoftBg,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: c.accent.withValues(alpha: 0.25),
                    blurRadius: 12,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Icon(icon, size: 30, color: c.accent),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.4, color: c.textMuted),
          ),
          const SizedBox(height: 12),
          visual,
        ],
      ),
    );
  }

  Widget _buildFloorSwitcherSlide(AppColors c) {
    return _buildSlideShell(
      c,
      spotlightTarget: 'SPOTLIGHT: TOP FLOOR & METRIC BAR',
      icon: Icons.layers_outlined,
      title: 'Welcome to CIIT WHMS',
      description:
          'Check live Wi-Fi signal and internet speed across all 8 CIIT Interweave floors before choosing a room.',
      visual: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surfaceCardInset,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            _tipRow(
              c,
              Icons.layers_outlined,
              'Floor Dropdown (Top-Left): Switch between 1st Floor through 8th Floor/Bleachers.',
            ),
            const SizedBox(height: 8),
            _tipRow(
              c,
              Icons.swap_horiz,
              'Signal / Speed Switch (Top-Right): Compare raw Wi-Fi strength (dBm) with actual download speed (Mbps).',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapOverlaySlide(AppColors c) {
    final legend = [
      (SignalCondition.strong.color, 'Strong / Fast', 'Smooth video & calls'),
      (SignalCondition.moderate.color, 'Moderate', 'Usable with occasional lag'),
      (SignalCondition.weak.color, 'Weak / Slow', 'Buffering or slow loads'),
      (SignalCondition.deadZone.color, 'Dead Zone', 'No connection / unusable'),
    ];

    return _buildSlideShell(
      c,
      spotlightTarget: 'SPOTLIGHT: INTERACTIVE FLOOR MAP & ⓘ',
      icon: Icons.map_outlined,
      title: 'Tap Rooms & Check Color Meaning',
      description:
          'Pinch to zoom and tap any room to view live stats. Tap the ⓘ Legend button anytime for exact thresholds or time filters:',
      visual: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surfaceCardInset,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: legend
              .map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: item.$1,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        item.$2,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '— ${item.$3}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: c.textMuted),
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  Widget _buildScanReportSlide(AppColors c) {
    return _buildSlideShell(
      c,
      spotlightTarget: 'SPOTLIGHT: BOTTOM TABS (WI-FI SCAN & REPORT)',
      icon: Icons.radar,
      title: '1-Tap Scan & Quick Reports',
      description:
          'Tap Scan Room inside any room popup to auto-start scanning right away, or use the bottom tabs:',
      visual: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surfaceCardInset,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            _tipRow(
              c,
              Icons.radar_outlined,
              'Wi-Fi Scan: Uses Auto AP detection or manual room selection to log real signal & speed.',
            ),
            const SizedBox(height: 8),
            _tipRow(
              c,
              Icons.rate_review_outlined,
              'Report: Rate whether a room feels Fast, Usable, Slow, or Dead in plain language.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfflineHelpSlide(AppColors c) {
    return _buildSlideShell(
      c,
      spotlightTarget: 'SPOTLIGHT: SYNC CACHE & ? HELP ICON',
      icon: Icons.cloud_sync_outlined,
      title: 'Offline-Ready + Context Help',
      description:
          'All 8 floor maps work offline out of the box, and any reports you save offline sync automatically when Wi-Fi returns.',
      visual: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surfaceCardInset,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            _tipRow(
              c,
              Icons.help_outline,
              'Tap the ? button in the top bar on any tab for tailored instructions on that screen.',
            ),
            const SizedBox(height: 8),
            _tipRow(
              c,
              Icons.dark_mode_outlined,
              'Switch between Light and Dark Mode anytime with the Sun / Moon icon.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _tipRow(AppColors c, IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: c.accent),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12, height: 1.35, color: c.textSecondary),
          ),
        ),
      ],
    );
  }
}
