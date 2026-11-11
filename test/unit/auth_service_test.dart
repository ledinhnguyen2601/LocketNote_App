import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/config/secrets.dart';
import 'package:locket_note/services/auth_service.dart';

void main() {
  group('AuthService Tests', () {
    test('Initial user is null when unauthenticated', () {
      final auth = AuthService(auth: null);
      expect(auth.currentUser, isNull);
    });

    test('signInWithGoogle throws when Firebase is uninitialized and sets lastAuthError', () async {
      final auth = AuthService(auth: null);
      expect(() => auth.signInWithGoogle(), throwsException);
      try {
        await auth.signInWithGoogle();
      } catch (_) {}
      expect(auth.lastAuthError, isNotNull);
      expect(auth.lastAuthError, contains('Firebase chưa được khởi tạo'));
    });

    test('AppSecrets has configured googleServerClientId', () {
      expect(AppSecrets.hasGoogleServerClientId, isTrue);
      expect(AppSecrets.googleServerClientId, contains('apps.googleusercontent.com'));
    });

    test('AuthService.formatLoginError formats human-readable Vietnamese error message', () {
      final err = Exception('Chưa cấu hình Google Server Client ID trong secrets.dart.');
      final formatted = AuthService.formatLoginError(err);
      expect(formatted, contains('Chưa cấu hình Google Server Client ID'));
    });

    test('AppUser holds user credentials correctly', () {
      const user = AppUser(
        uid: 'user_123',
        email: 'test@example.com',
        displayName: 'Nguyễn Văn A',
        photoUrl: 'https://example.com/avatar.jpg',
      );
      expect(user.uid, 'user_123');
      expect(user.email, 'test@example.com');
      expect(user.displayName, 'Nguyễn Văn A');
      expect(user.photoUrl, 'https://example.com/avatar.jpg');
    });
  });
}
