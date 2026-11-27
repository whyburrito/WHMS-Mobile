import 'package:flutter/material.dart';
import 'local_db_helper.dart';

/// Persisted Light / Dark theme controller backed by local SQLite preferences.
class ThemeController {
  ThemeController._internal();
  static final ThemeController instance = ThemeController._internal();

  static const String _prefKeyThemeMode = 'theme_mode';

  final ValueNotifier<ThemeMode> themeMode = ValueNotifier<ThemeMode>(
    ThemeMode.light,
  );

  bool get isDark => themeMode.value == ThemeMode.dark;

  Future<void> load() async {
    final saved = await LocalDbHelper.instance.getPreference(_prefKeyThemeMode);
    if (saved == 'dark') {
      themeMode.value = ThemeMode.dark;
    } else if (saved == 'light') {
      themeMode.value = ThemeMode.light;
    }
  }

  Future<void> toggle() async {
    final next = isDark ? ThemeMode.light : ThemeMode.dark;
    themeMode.value = next;
    await LocalDbHelper.instance.setPreference(
      _prefKeyThemeMode,
      next == ThemeMode.dark ? 'dark' : 'light',
    );
  }
}

/// Semantic surface, border, and typography tokens for Light and Dark modes.
class AppColors {
  final bool isDark;
  final Color scaffoldBg;
  final Color surface;
  final Color surfaceSubtle;
  final Color surfaceCardInset;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textHeadingMuted;
  final Color textMuted;
  final Color accent;
  final Color accentSoftBg;
  final Color accentText;
  final Color accentBannerBg;
  final Color accentBannerBorder;
  final Color accentBannerText;
  final Color successBg;
  final Color successText;
  final Color warningBg;
  final Color warningText;
  final Color warningBannerText;
  final Color dangerBg;
  final Color dangerText;

  const AppColors._({
    required this.isDark,
    required this.scaffoldBg,
    required this.surface,
    required this.surfaceSubtle,
    required this.surfaceCardInset,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textHeadingMuted,
    required this.textMuted,
    required this.accent,
    required this.accentSoftBg,
    required this.accentText,
    required this.accentBannerBg,
    required this.accentBannerBorder,
    required this.accentBannerText,
    required this.successBg,
    required this.successText,
    required this.warningBg,
    required this.warningText,
    required this.warningBannerText,
    required this.dangerBg,
    required this.dangerText,
  });

  static const AppColors light = AppColors._(
    isDark: false,
    scaffoldBg: Color(0xFFF8FAFC),
    surface: Colors.white,
    surfaceSubtle: Color(0xFFF1F5F9),
    surfaceCardInset: Color(0xFFF8FAFC),
    border: Color(0xFFE2E8F0),
    borderStrong: Color(0xFFCBD5E1),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    textHeadingMuted: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    accent: Color(0xFF2563EB),
    accentSoftBg: Color(0xFFDBEAFE),
    accentText: Color(0xFF1D4ED8),
    accentBannerBg: Color(0xFFEFF6FF),
    accentBannerBorder: Color(0xFFBFDBFE),
    accentBannerText: Color(0xFF1E40AF),
    successBg: Color(0xFFDCFCE7),
    successText: Color(0xFF15803D),
    warningBg: Color(0xFFFEF3C7),
    warningText: Color(0xFFB45309),
    warningBannerText: Color(0xFF92400E),
    dangerBg: Color(0xFFFEE2E2),
    dangerText: Color(0xFFB91C1C),
  );

  static const AppColors dark = AppColors._(
    isDark: true,
    scaffoldBg: Color(0xFF0B1220),
    surface: Color(0xFF111827),
    surfaceSubtle: Color(0xFF1E293B),
    surfaceCardInset: Color(0xFF162032),
    border: Color(0xFF263348),
    borderStrong: Color(0xFF334155),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFFCBD5E1),
    textHeadingMuted: Color(0xFF94A3B8),
    textMuted: Color(0xFF94A3B8),
    accent: Color(0xFF3B82F6),
    accentSoftBg: Color(0xFF1E3A5F),
    accentText: Color(0xFF93C5FD),
    accentBannerBg: Color(0xFF172554),
    accentBannerBorder: Color(0xFF1D4ED8),
    accentBannerText: Color(0xFF93C5FD),
    successBg: Color(0xFF14532D),
    successText: Color(0xFF86EFAC),
    warningBg: Color(0xFF451A03),
    warningText: Color(0xFFFCD34D),
    warningBannerText: Color(0xFFFDE68A),
    dangerBg: Color(0xFF450A0A),
    dangerText: Color(0xFFFCA5A5),
  );

  static AppColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}
