import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:locket_note/services/permission_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PermissionService & PermissionFlowResult Tests (T5)', () {
    test('PermissionFlowResult reports granted and denied states accurately', () {
      const allGranted = PermissionFlowResult(
        cameraStatus: PermissionStatus.granted,
        locationStatus: PermissionStatus.granted,
      );
      expect(allGranted.cameraGranted, isTrue);
      expect(allGranted.locationGranted, isTrue);
      expect(allGranted.hasPermanentlyDenied, isFalse);

      const cameraPermanentlyDenied = PermissionFlowResult(
        cameraStatus: PermissionStatus.permanentlyDenied,
        locationStatus: PermissionStatus.granted,
      );
      expect(cameraPermanentlyDenied.cameraGranted, isFalse);
      expect(cameraPermanentlyDenied.hasPermanentlyDenied, isTrue);

      const locationPermanentlyDenied = PermissionFlowResult(
        cameraStatus: PermissionStatus.granted,
        locationStatus: PermissionStatus.permanentlyDenied,
      );
      expect(locationPermanentlyDenied.cameraGranted, isTrue);
      expect(locationPermanentlyDenied.locationGranted, isFalse);
      expect(locationPermanentlyDenied.hasPermanentlyDenied, isTrue);
    });

    test('PermissionService singleton instance exists and isRequesting defaults to false', () {
      final service = PermissionService.instance;
      expect(service, isNotNull);
      expect(service.isRequesting, isFalse);
    });
  });
}

