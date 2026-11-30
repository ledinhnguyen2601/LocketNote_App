import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;

/// Default [FirebaseOptions] for use with your Firebase apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    throw UnsupportedError(
      'DefaultFirebaseOptions are only configured for web; '
      'Android uses native google-services.json via Firebase.initializeApp(). '
      '(platform: $defaultTargetPlatform)',
    );
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyC02fw1H2qrhjv6SoktSk8Ns9dQVZyEc_U',
    appId: '1:484174154191:web:e7d77725f64a66faf22aba',
    messagingSenderId: '484174154191',
    projectId: 'qlds-v3',
    authDomain: 'qlds-v3.firebaseapp.com',
    storageBucket: 'qlds-v3.firebasestorage.app',
    measurementId: 'G-XLB7WJ5X8C',
  );
}
