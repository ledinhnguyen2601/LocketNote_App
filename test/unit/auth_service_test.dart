import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/services/auth_service.dart';

void main() {
  group('AuthService Tests', () {
    test('Initial user is null when unauthenticated', () {
      final auth = AuthService(auth: null);
      expect(auth.currentUser, isNull);
    });

    test('Mock sign-in and sign-out transition flow', () async {
      final auth = AuthService(auth: null);

      final user = await auth.signInWithGoogle();
      expect(user, isNotNull);
      expect(user?.email, 'user@example.com');
      expect(auth.currentUser, isNotNull);

      await auth.signOut();
      expect(auth.currentUser, isNull);
    });
  });
}

