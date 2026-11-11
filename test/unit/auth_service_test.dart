import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/services/auth_service.dart';

void main() {
  group('AuthService Tests', () {
    test('Initial user is null when unauthenticated', () {
      final auth = AuthService(auth: null);
      expect(auth.currentUser, isNull);
    });

    test('signInWithGoogle throws when Firebase is uninitialized', () async {
      final auth = AuthService(auth: null);
      expect(() => auth.signInWithGoogle(), throwsException);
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
