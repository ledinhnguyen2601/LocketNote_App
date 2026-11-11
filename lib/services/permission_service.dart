import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionFlowResult {
  final PermissionStatus cameraStatus;
  final PermissionStatus locationStatus;

  const PermissionFlowResult({
    required this.cameraStatus,
    required this.locationStatus,
  });

  bool get cameraGranted => cameraStatus.isGranted;
  bool get locationGranted => locationStatus.isGranted;
  bool get hasPermanentlyDenied =>
      cameraStatus.isPermanentlyDenied || locationStatus.isPermanentlyDenied;
}

class PermissionService {
  PermissionService._();
  static final PermissionService instance = PermissionService._();

  bool _isRequesting = false;
  bool get isRequesting => _isRequesting;

  /// Concurrency guard ensures only one sequential request can run at any time (T5 b).
  Future<PermissionFlowResult> requestPermissionsSequentially({
    void Function(bool cameraGranted)? onCameraResult,
  }) async {
    if (_isRequesting) {
      debugPrint('Permission request already in progress, returning current statuses.');
      return checkPermissions();
    }

    _isRequesting = true;
    try {
      // 1. Request CAMERA first and await it (T5 a)
      var cameraStatus = await Permission.camera.status;
      if (!cameraStatus.isGranted && !cameraStatus.isPermanentlyDenied) {
        cameraStatus = await Permission.camera.request();
      }

      final cameraGranted = cameraStatus.isGranted;
      // Immediately notify caller so camera preview can show right away (T5 c)
      onCameraResult?.call(cameraGranted);

      // 2. Request LOCATION second with a 10s timeout (T5 a)
      var locationStatus = await Permission.location.status;
      if (!locationStatus.isGranted && !locationStatus.isPermanentlyDenied) {
        try {
          locationStatus = await Permission.location.request().timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              debugPrint('Location permission request timed out after 10s.');
              return PermissionStatus.denied;
            },
          );
        } catch (e) {
          debugPrint('Location permission request error: $e');
          locationStatus = PermissionStatus.denied;
        }
      }

      return PermissionFlowResult(
        cameraStatus: cameraStatus,
        locationStatus: locationStatus,
      );
    } finally {
      _isRequesting = false;
    }
  }

  /// Re-checks current permission statuses without showing prompt dialogs.
  Future<PermissionFlowResult> checkPermissions() async {
    final camera = await Permission.camera.status;
    final location = await Permission.location.status;
    return PermissionFlowResult(
      cameraStatus: camera,
      locationStatus: location,
    );
  }
}

