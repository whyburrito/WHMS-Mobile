import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Authentication and Role-Based Access Control (RBAC) service for WHMS-Mobile
/// (PB01 & PB02).
///
/// Mirrors the web dashboard's `AuthProvider.jsx`:
/// 1. Authenticates via Firebase Email/Password.
/// 2. Resolves role (`'admin'` vs `'user'`) from custom claims or `users/{uid}`.
/// 3. Supports an optional Offline Field Mode so campus surveyors can still
///    collect SQLite telemetry when starting the app inside a complete dead zone.
class AuthService extends ChangeNotifier {
  AuthService._internal({
    FirebaseAuth? firebaseAuth,
    FirebaseFirestore? firestore,
  })  : _auth = firebaseAuth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance {
    _init();
  }

  static final AuthService instance = AuthService._internal();

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  User? _currentUser;
  String _userRole = 'user';
  bool _isAdmin = false;
  bool _offlineFieldMode = false;
  bool _isLoading = true;
  String? _errorMessage;

  StreamSubscription<User?>? _authSub;

  User? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null || _offlineFieldMode;
  bool get isOfflineFieldMode => _offlineFieldMode && _currentUser == null;
  String get userId => _currentUser?.uid ?? 'field-surveyor-local';
  String get userEmail =>
      _currentUser?.email ??
      (_offlineFieldMode ? 'field-surveyor@ciit.edu.ph (Offline)' : 'Guest');
  String get userRole => _userRole;
  bool get isAdmin => _isAdmin;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  void _init() {
    _authSub = _auth.authStateChanges().listen((user) async {
      _currentUser = user;
      if (user != null) {
        _offlineFieldMode = false;
        await _resolveUserRole(user);
      } else if (!_offlineFieldMode) {
        _userRole = 'user';
        _isAdmin = false;
      }
      _isLoading = false;
      notifyListeners();
    });
  }

  /// Resolves RBAC role from custom claims or Firestore `users/{uid}` document.
  Future<void> _resolveUserRole(User user) async {
    try {
      final tokenResult = await user.getIdTokenResult();
      final claims = tokenResult.claims;
      if (claims != null &&
          (claims['admin'] == true || claims['role'] == 'admin')) {
        _userRole = 'admin';
        _isAdmin = true;
        return;
      }

      final docSnap = await _firestore.collection('users').doc(user.uid).get();
      if (docSnap.exists) {
        final data = docSnap.data();
        final role = (data?['role'] as String?)?.toLowerCase() ?? 'user';
        _userRole = role;
        _isAdmin = role == 'admin';
      } else {
        // Ensure profile document exists for newly signed-in user
        await _firestore.collection('users').doc(user.uid).set({
          'email': user.email ?? '',
          'role': 'user',
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        _userRole = 'user';
        _isAdmin = false;
      }
    } catch (e) {
      debugPrint('AuthService: role lookup fallback to standard user – $e');
      _userRole = 'user';
      _isAdmin = false;
    }
  }

  /// Sign in with email and password.
  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    _errorMessage = null;
    notifyListeners();

    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      if (credential.user != null) {
        await _resolveUserRole(credential.user!);
      }
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = _friendlyAuthError(e);
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Authentication failed: $e';
      notifyListeners();
      return false;
    }
  }

  /// Register a new account and initialize its RBAC profile document in Firestore.
  Future<bool> register({
    required String email,
    required String password,
    String role = 'user',
  }) async {
    _errorMessage = null;
    notifyListeners();

    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user != null) {
        try {
          await _firestore.collection('users').doc(user.uid).set({
            'email': user.email ?? email.trim(),
            'role': role,
            'createdAt': FieldValue.serverTimestamp(),
          });
        } catch (e) {
          debugPrint('AuthService: could not write initial user doc – $e');
        }
        _userRole = role;
        _isAdmin = role == 'admin';
      }
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = _friendlyAuthError(e);
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Registration failed: $e';
      notifyListeners();
      return false;
    }
  }

  /// Enter Offline Field Mode so a surveyor in a dead zone can still collect
  /// local SQLite telemetry and sync later when connectivity returns.
  void enterOfflineFieldMode() {
    _errorMessage = null;
    _offlineFieldMode = true;
    _userRole = 'user';
    _isAdmin = false;
    notifyListeners();
  }

  /// Sign out current user.
  Future<void> signOut() async {
    _errorMessage = null;
    _offlineFieldMode = false;
    await _auth.signOut();
    _currentUser = null;
    _userRole = 'user';
    _isAdmin = false;
    notifyListeners();
  }

  String _friendlyAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
      case 'invalid-credential':
        return 'Invalid email or password. Please check your credentials.';
      case 'wrong-password':
        return 'Incorrect password. Please try again.';
      case 'email-already-in-use':
        return 'An account already exists with that email address.';
      case 'weak-password':
        return 'Password must be at least 6 characters long.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'network-request-failed':
        return 'Network unavailable. You can use Offline Field Mode in dead zones.';
      default:
        return e.message ?? 'Authentication error (${e.code}).';
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
