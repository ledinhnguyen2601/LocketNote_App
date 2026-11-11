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
}

class AuthService {
  final FirebaseAuth? _auth;
  final StreamController<AppUser?> _authStateController = StreamController<AppUser?>.broadcast();

  // ignore: prefer_initializing_formals
  AuthService({FirebaseAuth? auth}) : _auth = auth {
    _init();
  }

  void _init() {
    final auth = _auth;
    if (auth != null) {
      auth.authStateChanges().listen((user) {
        if (user != null) {
          _authStateController.add(AppUser.fromFirebase(user));
        } else {
          _authStateController.add(null);
        }
      });
    }
  }

  bool get isFirebaseAvailable => _auth != null && Firebase.apps.isNotEmpty;

  AppUser? get currentUser {
    final user = _auth?.currentUser;
    if (user != null) {
      return AppUser.fromFirebase(user);
    }
    return null;
  }

  Stream<AppUser?> get authStateChanges => _authStateController.stream;

  Future<AppUser?> signInWithGoogle() async {
    final auth = _auth;
    if (auth == null || Firebase.apps.isEmpty) {
      throw Exception('Firebase chưa được khởi tạo. Vui lòng kiểm tra file cấu hình.');
    }

    try {
      final GoogleSignInAccount googleAccount = await GoogleSignIn.instance.authenticate();
      final GoogleSignInAuthentication googleAuth = googleAccount.authentication;
      final AuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential = await auth.signInWithCredential(credential);
      if (userCredential.user != null) {
        final user = AppUser.fromFirebase(userCredential.user!);
        _authStateController.add(user);
        return user;
      }
      return null;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        // User dismissed the Google account chooser
        return null;
      }
      debugPrint('Google Sign-In Exception: ${e.code} - ${e.description}');
      rethrow;
    } catch (e) {
      debugPrint('Google Sign-in error: $e');
      rethrow;
    }
  }

  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    if (_auth != null) {
      await _auth.signOut();
    }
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
