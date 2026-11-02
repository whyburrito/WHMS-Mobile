import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'services/sync_service.dart';

/// WHMS-Mobile entry point.
///
/// Initialises Firebase and starts the background [SyncService] before
/// handing off to the widget tree. The UI layer is intentionally minimal
/// at this stage — focus is on the offline-first data layer.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Start the background sync service so it can react to connectivity
  // changes throughout the app lifecycle.
  final syncService = SyncService();
  syncService.startListening();

  runApp(const WhmsApp());
}

class WhmsApp extends StatelessWidget {
  const WhmsApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WHMS Mobile',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      home: const Scaffold(
        body: Center(
          child: Text('WHMS-Mobile – Data Layer Initialized'),
        ),
      ),
    );
  }
}
