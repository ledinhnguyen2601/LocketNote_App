import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AppUser {
  final String uid;
  final String? email;
  final String? displayName;
  final String? photoUrl;

  const AppUser({
    required this.uid,
    this.email,
    this.displayName,
    this.photoUrl,
  });

  factory AppUser.fromFirebase(User user) {
    return AppUser(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      photoUrl: user.photoURL,
    );
  }

  static const AppUser mockUser = AppUser(
    uid: 'mock_user_123',
    email: 'user@example.com',
    displayName: 'Người Dùng Thử',
    photoUrl: null,
  );
}

class AuthService {
  final FirebaseAuth? _auth;

  bool _isFirebaseInitialized = false;
  AppUser? _currentMockUser;
  final StreamController<AppUser?> _authStateController = StreamController<AppUser?>.broadcast();

  // ignore: prefer_initializing_formals
  AuthService({FirebaseAuth? auth}) : _auth = auth {
    _init();
  }

  Future<void> _init() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        _isFirebaseInitialized = true;
      }
    } catch (e) {
      debugPrint('Firebase not initialized: $e');
      _isFirebaseInitialized = false;
    }

    if (_isFirebaseInitialized && _auth != null) {
      _auth.authStateChanges().listen((user) {
        if (user != null) {
          _authStateController.add(AppUser.fromFirebase(user));
        } else {
          _authStateController.add(null);
        }
      });
    } else {
      _authStateController.add(_currentMockUser);
    }
  }

  bool get isFirebaseAvailable => _isFirebaseInitialized && _auth != null;

  AppUser? get currentUser {
    if (isFirebaseAvailable && _auth?.currentUser != null) {
      return AppUser.fromFirebase(_auth!.currentUser!);
    }
    return _currentMockUser;
  }

  Stream<AppUser?> get authStateChanges => _authStateController.stream;

  Future<AppUser?> signInWithGoogle() async {
    if (isFirebaseAvailable && _auth != null) {
      try {
        final GoogleSignInAccount googleAccount = await GoogleSignIn.instance.authenticate();
        final GoogleSignInAuthentication googleAuth = googleAccount.authentication;
        final AuthCredential credential = GoogleAuthProvider.credential(
          idToken: googleAuth.idToken,
        );

        final UserCredential userCredential = await _auth.signInWithCredential(credential);
        if (userCredential.user != null) {
          final user = AppUser.fromFirebase(userCredential.user!);
          _authStateController.add(user);
          return user;
        }
      } catch (e) {
        debugPrint('Google Sign-in error: $e');
        rethrow;
      }
    } else {
      // Mock / Offline fallback when google-services.json is pending
      _currentMockUser = AppUser.mockUser;
      _authStateController.add(_currentMockUser);
      return _currentMockUser;
    }
    return null;
  }

  Future<void> signOut() async {
    if (isFirebaseAvailable && _auth != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
      await _auth.signOut();
    }
    _currentMockUser = null;
    _authStateController.add(null);
  }
}

final authServiceProvider = Provider<AuthService>((ref) {
  FirebaseAuth? auth;
  try {
    if (Firebase.apps.isNotEmpty) {
      auth = FirebaseAuth.instance;
    }
  } catch (_) {}
  return AuthService(auth: auth);
});

final authStateProvider = StreamProvider<AppUser?>((ref) {
  final authService = ref.watch(authServiceProvider);
  return authService.authStateChanges;
});
