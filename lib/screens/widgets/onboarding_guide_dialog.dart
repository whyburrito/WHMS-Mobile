import 'package:flutter/material.dart';
import '../../models/campus_room.dart';
import '../../services/theme_controller.dart';

/// Swipeable 4-step Quick-Start Tutorial shown automatically on first boot
/// and re-openable anytime via the `?` Help button in the app bar.
class OnboardingGuideDialog extends StatefulWidget {
  const OnboardingGuideDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const OnboardingGuideDialog(),
    );
  }

  @override
  State<OnboardingGuideDialog> createState() => _OnboardingGuideDialogState();
}

class _OnboardingGuideDialogState extends State<OnboardingGuideDialog> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;

  static const int _totalPages = 4;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goNext() {
    if (_pageIndex < _totalPages - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    } else {
      Navigator.of(context).pop();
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
        side: BorderSide(color: c.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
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
                      'QUICK GUIDE • ${_pageIndex + 1} OF $_totalPages',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                        color: c.accentText,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: c.textMuted,
                    ),
                    child: const Text('Skip'),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Swipeable guide slides
              SizedBox(
                height: 310,
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (idx) => setState(() => _pageIndex = idx),
                  children: [
                    _buildWelcomeSlide(c),
                    _buildHeatMapSlide(c),
                    _buildScanReportSlide(c),
                    _buildOfflineSlide(c),
                  ],
                ),
              ),

              const SizedBox(height: 12),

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
              const SizedBox(height: 16),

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
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: c.accentSoftBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 30, color: c.accent),
            ),
          ),
          const SizedBox(height: 14),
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
          const SizedBox(height: 14),
          visual,
        ],
      ),
    );
  }

  Widget _buildWelcomeSlide(AppColors c) {
    return _buildSlideShell(
      c,
      icon: Icons.wifi_tethering,
      title: 'Welcome to CIIT WHMS',
      description:
          'Check live Wi-Fi signal strength and real internet speed across all 8 floors of CIIT Interweave before choosing a room.',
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
              'Use the top floor dropdown to switch between the 1st Floor and 8th Floor/Bleachers.',
            ),
            const SizedBox(height: 8),
            _tipRow(
              c,
              Icons.touch_app_outlined,
              'Pinch to zoom the map and tap any room (or list card below) to inspect its Wi-Fi health.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeatMapSlide(AppColors c) {
    final legend = [
      (SignalCondition.strong.color, 'Strong / Fast', 'Smooth browsing & calls'),
      (SignalCondition.moderate.color, 'Moderate', 'Usable with occasional lag'),
      (SignalCondition.weak.color, 'Weak / Slow', 'Buffering or slow loads'),
      (SignalCondition.deadZone.color, 'Dead Zone', 'No connection / unusable'),
      (SignalCondition.noData.color, 'No Data', 'Not yet measured'),
    ];

    return _buildSlideShell(
      c,
      icon: Icons.map_outlined,
      title: 'Reading the Heat Map',
      description:
          'Toggle between Signal (dBm) and Speed (Mbps) at the top of the map. Room colors show current Wi-Fi health:',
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
                  padding: const EdgeInsets.symmetric(vertical: 3),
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
      icon: Icons.radar,
      title: 'Scan & Report Wi-Fi',
      description:
          'Help keep the campus map accurate using the tabs at the bottom of the screen:',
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
              'Wi-Fi Scan: Measures live signal (dBm), download speed (Mbps), and ping for your room.',
            ),
            const SizedBox(height: 10),
            _tipRow(
              c,
              Icons.rate_review_outlined,
              'Report: Rate how fast or slow the internet feels in your room in plain language.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfflineSlide(AppColors c) {
    return _buildSlideShell(
      c,
      icon: Icons.cloud_sync_outlined,
      title: 'Works Even in Dead Zones',
      description:
          'All 8 floor plans are built into the app, and any reports or scans you log offline are safely saved on your phone.',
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
              Icons.sync,
              'Sync Cache automatically uploads your saved reports once Wi-Fi or mobile data reconnects.',
            ),
            const SizedBox(height: 8),
            _tipRow(
              c,
              Icons.help_outline,
              'Tap the ? icon in the top bar anytime to view this guide again.',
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
