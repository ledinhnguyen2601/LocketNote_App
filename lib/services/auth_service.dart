import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../config/secrets.dart';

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
  String? _lastAuthError;

  static bool _isGoogleSignInInitialized = false;
  static Future<void>? _initFuture;

  /// Initializes Google Sign-In with serverClientId once (Task 2).
  static Future<void> ensureGoogleSignInInitialized() async {
    if (_isGoogleSignInInitialized) return;
    if (_initFuture != null) return _initFuture;

    _initFuture = () async {
      if (kIsWeb) {
        try {
          if (Firebase.apps.isNotEmpty) {
            await FirebaseAuth.instance.getRedirectResult();
          }
        } catch (e) {
          debugPrint('Firebase Web getRedirectResult warning: $e');
        }
        _isGoogleSignInInitialized = true;
        return;
      }
      final serverClientId = AppSecrets.googleServerClientId.trim();
      if (!AppSecrets.hasGoogleServerClientId) {
        debugPrint('Google Sign-In initialization skipped: googleServerClientId is empty.');
        return;
      }
      try {
        await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
        _isGoogleSignInInitialized = true;
      } catch (e) {
        debugPrint('GoogleSignIn.instance.initialize error: $e');
        rethrow;
      }
    }();

    try {
      await _initFuture;
    } catch (_) {
      _initFuture = null;
      rethrow;
    }
  }

  /// Converts any login error to a short, user-readable Vietnamese message (Task 5).
  static String formatLoginError(Object error) {
    if (error is GoogleSignInException) {
      return 'Đăng nhập Google thất bại, mã lỗi: ${error.code.name}';
    }
    if (error is FirebaseAuthException) {
      return 'Đăng nhập Firebase thất bại, mã lỗi: ${error.code}';
    }
    final msg = error.toString();
    if (msg.contains('Google Server Client ID')) {
      return 'Chưa cấu hình Google Server Client ID';
    }
    if (msg.contains('idToken')) {
      return 'Không nhận được mã xác thực idToken';
    }
    if (msg.startsWith('Exception: ')) {
      return msg.substring(11);
    }
    return 'Đăng nhập thất bại: $msg';
  }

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
  String? get lastAuthError => _lastAuthError;

  void setLastAuthError(String? error) {
    _lastAuthError = error;
  }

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
      const err = 'Firebase chưa được khởi tạo. Vui lòng kiểm tra file cấu hình.';
      _lastAuthError = err;
      throw Exception(err);
    }

    if (!AppSecrets.hasGoogleServerClientId) {
      const err = 'Chưa cấu hình Google Server Client ID trong secrets.dart.';
      _lastAuthError = err;
      throw Exception(err);
    }

    if (kIsWeb) {
      try {
        final provider = GoogleAuthProvider();
        UserCredential userCredential;
        try {
          userCredential = await auth.signInWithPopup(provider);
        } on FirebaseAuthException catch (e) {
          if (e.code == 'popup-blocked' ||
              e.code == 'operation-not-supported-in-this-environment') {
            await auth.signInWithRedirect(provider);
            return null;
          }
          rethrow;
        }
        if (userCredential.user != null) {
          final user = AppUser.fromFirebase(userCredential.user!);
          _authStateController.add(user);
          _lastAuthError = null;
          return user;
        }
        return null;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'popup-closed-by-user' ||
            e.code == 'cancelled-popup-request') {
          return null;
        }
        _lastAuthError = 'FirebaseAuthException(code: ${e.code}, message: ${e.message})';
        debugPrint('Firebase Web Auth Exception: $_lastAuthError');
        rethrow;
      } catch (e) {
        _lastAuthError = e.toString();
        debugPrint('Web Google Sign-in error: $_lastAuthError');
        rethrow;
      }
    }

    try {
      await ensureGoogleSignInInitialized();

      final GoogleSignInAccount googleAccount = await GoogleSignIn.instance.authenticate();
      final GoogleSignInAuthentication googleAuth = googleAccount.authentication;

      final idToken = googleAuth.idToken;
      if (idToken == null || idToken.isEmpty) {
        const err = 'Không nhận được idToken từ Google Authentication.';
        _lastAuthError = err;
        throw Exception(err);
      }

      final AuthCredential credential = GoogleAuthProvider.credential(
        idToken: idToken,
      );

      final UserCredential userCredential = await auth.signInWithCredential(credential);
      if (userCredential.user != null) {
        final user = AppUser.fromFirebase(userCredential.user!);
        _authStateController.add(user);
        _lastAuthError = null;
        return user;
      }
      return null;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        // User dismissed Google sign-in sheet
        return null;
      }
      _lastAuthError = 'GoogleSignInException(code: ${e.code.name}, description: ${e.description})';
      debugPrint('Google Sign-In Exception: $_lastAuthError');
      rethrow;
    } on FirebaseAuthException catch (e) {
      _lastAuthError = 'FirebaseAuthException(code: ${e.code}, message: ${e.message})';
      debugPrint('Firebase Auth Exception: $_lastAuthError');
      rethrow;
    } catch (e) {
      _lastAuthError = e.toString();
      debugPrint('Google Sign-in error: $_lastAuthError');
      rethrow;
    }
  }

  Future<void> signOut() async {
    if (!kIsWeb) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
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
