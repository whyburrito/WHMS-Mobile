import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../home_shell.dart';
import 'login_screen.dart';

/// Authentication gate that routes users to [LoginScreen] when signed out
/// or [HomeShell] when authenticated (or in Offline Field Mode).
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) {
        final auth = AuthService.instance;
        if (auth.isLoading) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (auth.isAuthenticated) {
          return const HomeShell();
        }

        return const LoginScreen();
      },
    );
  }
}
