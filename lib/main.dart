import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'screens/auth/auth_gate.dart';
import 'services/sync_service.dart';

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
    return MaterialApp(
      title: 'CIIT WHMS Mobile',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
        useMaterial3: true,
      ),
      home: homeOverride ?? const AuthGate(),
    );
  }
}
