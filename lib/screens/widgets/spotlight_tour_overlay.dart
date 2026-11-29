import 'package:flutter/material.dart';
import '../../services/local_db_helper.dart';
import '../../services/theme_controller.dart';
import 'onboarding_guide_dialog.dart';

/// Descriptor for one step of the interactive spotlight coach-mark tour.
class SpotlightStep {
  final GlobalKey targetKey;
  final String title;
  final String body;

  const SpotlightStep({
    required this.targetKey,
    required this.title,
    required this.body,
  });
}

/// Interactive darkened-backdrop spotlight coach-mark overlay that highlights
/// each live UI control on the screen step by step with concise tooltips.
class SpotlightTourOverlay extends StatefulWidget {
  final List<SpotlightStep> steps;
  final String prefKey;
  final String dontShowLabel;

  const SpotlightTourOverlay({
    super.key,
    required this.steps,
    this.prefKey = OnboardingGuideDialog.prefKeyHasSeenOnboarding,
    this.dontShowLabel = "Don't show on startup",
  });

  static Future<void> show(
    BuildContext context, {
    required List<SpotlightStep> steps,
    String prefKey = OnboardingGuideDialog.prefKeyHasSeenOnboarding,
    String dontShowLabel = "Don't show on startup",
  }) {
    if (steps.isEmpty) return Future<void>.value();
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Quick Tour',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogCtx, _, _) => SpotlightTourOverlay(
        steps: steps,
        prefKey: prefKey,
        dontShowLabel: dontShowLabel,
      ),
    );
  }

  @override
  State<SpotlightTourOverlay> createState() => _SpotlightTourOverlayState();
}

class _SpotlightTourOverlayState extends State<SpotlightTourOverlay> {
  int _index = 0;
  bool _dontShowAgain = true;

  @override
  void initState() {
    super.initState();
    _ensureCurrentStepVisible();
  }

  void _ensureCurrentStepVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final stepKey = widget.steps[_index].targetKey;
      final ctx = stepKey.currentContext;
      if (ctx == null || Scrollable.maybeOf(ctx) == null) return;

      final rect = _resolveTargetRect(stepKey);
      final media = MediaQuery.of(context);
      final safeTop = media.padding.top + kToolbarHeight + 8;
      final safeBottom = media.size.height - media.padding.bottom - 88;
      final alreadyVisible =
          rect != null && rect.top >= safeTop && rect.bottom <= safeBottom;
      if (alreadyVisible) return;

      await Scrollable.ensureVisible(
        ctx,
        alignment: 0.35,
        duration: Duration.zero,
      );
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    });
  }

  Rect? _resolveTargetRect(GlobalKey key) {
    final ctx = key.currentContext;
    final renderObj = ctx?.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return null;
    final origin = renderObj.localToGlobal(Offset.zero);
    return (origin & renderObj.size).inflate(6);
  }

  Future<void> _finish() async {
    await LocalDbHelper.instance.setPreference(
      widget.prefKey,
      _dontShowAgain ? '1' : '0',
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _next() {
    if (_index < widget.steps.length - 1) {
      setState(() => _index++);
      _ensureCurrentStepVisible();
    } else {
      _finish();
    }
  }

  void _back() {
    if (_index > 0) {
      setState(() => _index--);
      _ensureCurrentStepVisible();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final media = MediaQuery.of(context);
    final step = widget.steps[_index];
    final targetRect = _resolveTargetRect(step.targetKey);
    final screenH = media.size.height;
    final isUpperTarget =
        targetRect == null || targetRect.center.dy < screenH * 0.52;

    final tooltipCard = Material(
      color: c.surface,
      elevation: 10,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.borderStrong, width: 1),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: c.accentSoftBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'STEP ${_index + 1} OF ${widget.steps.length}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: c.accentText,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _finish,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: c.textMuted,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Skip'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              step.title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              step.body,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _dontShowAgain = !_dontShowAgain),
              child: Row(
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
                    widget.dontShowLabel,
                    style: TextStyle(fontSize: 11, color: c.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (_index > 0) ...[
                  TextButton(
                    onPressed: _back,
                    style: TextButton.styleFrom(
                      foregroundColor: c.textSecondary,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    child: const Text('Back'),
                  ),
                  const SizedBox(width: 6),
                ],
                FilledButton(
                  onPressed: _next,
                  style: FilledButton.styleFrom(
                    backgroundColor: c.headerBg,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    _index == widget.steps.length - 1 ? 'Done' : 'Next',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _SpotlightScrimPainter(
                targetRect: targetRect,
                ringColor: c.accent,
              ),
            ),
          ),
          if (targetRect == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: tooltipCard,
                ),
              ),
            )
          else if (isUpperTarget)
            Positioned(
              left: 16,
              right: 16,
              top: (targetRect.bottom + 14).clamp(
                media.padding.top + 12,
                screenH - 250,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: tooltipCard,
                ),
              ),
            )
          else
            Positioned(
              left: 16,
              right: 16,
              bottom: ((screenH - targetRect.top) + 14).clamp(
                media.padding.bottom + 12,
                screenH - 250,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: tooltipCard,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SpotlightScrimPainter extends CustomPainter {
  final Rect? targetRect;
  final Color ringColor;

  const _SpotlightScrimPainter({
    required this.targetRect,
    required this.ringColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final scrimPaint = Paint()..color = Colors.black.withValues(alpha: 0.74);

    if (targetRect == null) {
      canvas.drawPath(full, scrimPaint);
      return;
    }

    final cutoutRRect = RRect.fromRectAndRadius(
      targetRect!,
      const Radius.circular(12),
    );
    final combined = Path.combine(
      PathOperation.difference,
      full,
      Path()..addRRect(cutoutRRect),
    );
    canvas.drawPath(combined, scrimPaint);

    canvas.drawRRect(
      cutoutRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = ringColor,
    );
  }

  @override
  bool shouldRepaint(covariant _SpotlightScrimPainter oldDelegate) =>
      oldDelegate.targetRect != targetRect ||
      oldDelegate.ringColor != ringColor;
}
