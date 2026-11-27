import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'screens/auth/auth_gate.dart';
import 'services/sync_service.dart';
import 'services/theme_controller.dart';

/// WHMS-Mobile entry point.
///
/// Initialises Firebase using [DefaultFirebaseOptions.currentPlatform] and
/// starts the singleton background [SyncService] before launching [WhmsApp].
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase initialization warning: $e');
  }

  // Load persisted light/dark preference before building the UI.
  await ThemeController.instance.load();

  // Start the background sync service so it reacts to connectivity changes
  // and SQLite writes throughout the app lifecycle.
  await SyncService.instance.startListening();

  runApp(const WhmsApp());
}

class WhmsApp extends StatelessWidget {
  final Widget? homeOverride;

  const WhmsApp({super.key, this.homeOverride});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance.themeMode,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'CIIT WHMS Mobile',
          debugShowCheckedModeBanner: false,
          themeMode: mode,
          theme: ThemeData(
            brightness: Brightness.light,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF2563EB),
              brightness: Brightness.light,
            ),
            scaffoldBackgroundColor: AppColors.light.scaffoldBg,
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            brightness: Brightness.dark,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF3B82F6),
              brightness: Brightness.dark,
            ),
            scaffoldBackgroundColor: AppColors.dark.scaffoldBg,
            useMaterial3: true,
          ),
          home: homeOverride ?? const AuthGate(),
        );
      },
    );
  }
}
