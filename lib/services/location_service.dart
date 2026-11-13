import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class LocationData {
  final double? lat;
  final double? lng;
  final String? address;

  const LocationData({
    this.lat,
    this.lng,
    this.address,
  });

  bool get isReady => lat != null && lng != null;

  String get watermarkLine {
    if (address != null && address!.isNotEmpty) {
      return address!;
    }
    if (lat != null && lng != null) {
      return '${lat!.toStringAsFixed(4)}, ${lng!.toStringAsFixed(4)}';
    }
    return 'Không có vị trí';
  }
}

class LocationService {
  static final Geocoding _geocoding = Geocoding();

  // In-memory 2-minute position cache (Task B2 b)
  static LocationData? _cachedLocation;
  static DateTime? _cachedTime;
  static const Duration cacheDuration = Duration(minutes: 2);

  static bool get hasValidCache {
    if (_cachedLocation == null || _cachedTime == null) return false;
    return DateTime.now().difference(_cachedTime!) < cacheDuration;
  }

  static LocationData? get cachedLocation => hasValidCache ? _cachedLocation : null;

  /// Starts progressive location fix (Task B2 a, b, e):
  /// 1. Reuses valid 2-minute cached location if available.
  /// 2. Returns last known position immediately for fast UI feedback.
  /// 3. Requests fresh fix with balanced accuracy and a 6-second timeout.
  /// 4. Resolves address via reverse geocoding with timing.
  /// Emits updates progressively via [onUpdate].
  static Future<LocationData> startLocationFix({
    void Function(LocationData)? onUpdate,
  }) async {
    final totalSw = Stopwatch()..start();

    // 1. Check in-memory 2-minute cache
    if (hasValidCache && _cachedLocation != null) {
      debugPrint('[LOC] Using 2-minute cached position: ${_cachedLocation!.lat}, ${_cachedLocation!.lng} in ${totalSw.elapsedMilliseconds}ms');
      onUpdate?.call(_cachedLocation!);
      return _cachedLocation!;
    }

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('[LOC] Location service disabled');
        return const LocationData();
      }

      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        debugPrint('[LOC] Location permission denied: $permission');
        return const LocationData();
      }

      Position? position;

      // 2. Immediate last known position (fast first fix)
      final firstFixSw = Stopwatch()..start();
      try {
        position = await Geolocator.getLastKnownPosition();
        if (position != null) {
          final firstFixMs = firstFixSw.elapsedMilliseconds;
          debugPrint('[LOC] First fix from last known: ${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)} in ${firstFixMs}ms');
          final partial = LocationData(lat: position.latitude, lng: position.longitude);
          onUpdate?.call(partial);
        }
      } catch (e) {
        debugPrint('[LOC] getLastKnownPosition failed: $e');
      }

      // 3. Fresh fix with balanced accuracy and 6s timeout (Task B2 b)
      final freshSw = Stopwatch()..start();
      try {
        final freshPos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 6),
          ),
        ).timeout(const Duration(seconds: 6));
        position = freshPos;
        final freshMs = freshSw.elapsedMilliseconds;
        debugPrint('[LOC] Fresh fix obtained: ${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)} in ${freshMs}ms (total: ${totalSw.elapsedMilliseconds}ms)');
        onUpdate?.call(LocationData(lat: position.latitude, lng: position.longitude));
      } catch (e) {
        debugPrint('[LOC] Fresh fix timed out or failed (${freshSw.elapsedMilliseconds}ms): $e');
      }

      if (position == null) {
        return const LocationData();
      }

      // 4. Reverse geocode with timing (Task B2 e)
      String? address;
      final addrSw = Stopwatch()..start();
      try {
        final placemarks = await _geocoding.placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        ).timeout(const Duration(seconds: 3));

        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          final List<String> parts = [];
          if (place.street != null && place.street!.isNotEmpty) parts.add(place.street!);
          if (place.subAdministrativeArea != null && place.subAdministrativeArea!.isNotEmpty) {
            parts.add(place.subAdministrativeArea!);
          } else if (place.administrativeArea != null && place.administrativeArea!.isNotEmpty) {
            parts.add(place.administrativeArea!);
          }
          if (parts.isNotEmpty) {
            address = parts.join(', ');
          }
        }
        debugPrint('[LOC] Time to address: ${addrSw.elapsedMilliseconds}ms (address: $address)');
      } catch (e) {
        debugPrint('[LOC] Reverse geocode unavailable/timed out (${addrSw.elapsedMilliseconds}ms): $e');
      }

      final result = LocationData(
        lat: position.latitude,
        lng: position.longitude,
        address: address,
      );

      _cachedLocation = result;
      _cachedTime = DateTime.now();
      onUpdate?.call(result);
      return result;
    } catch (e) {
      debugPrint('[LOC] Error during location acquisition: $e');
      return const LocationData();
    }
  }

  /// Convenience method matching previous signature for backward compatibility.
  static Future<LocationData> getCurrentLocation() async {
    return await startLocationFix();
  }

  /// Reverse geocodes given lat/lng to human-readable address. Returns null if offline/failed.
  static Future<String?> reverseGeocode(double lat, double lng) async {
    final sw = Stopwatch()..start();
    try {
      final placemarks = await _geocoding.placemarkFromCoordinates(lat, lng).timeout(const Duration(seconds: 4));
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final List<String> parts = [];
        if (place.street != null && place.street!.isNotEmpty) parts.add(place.street!);
        if (place.subAdministrativeArea != null && place.subAdministrativeArea!.isNotEmpty) {
          parts.add(place.subAdministrativeArea!);
        }
        if (place.administrativeArea != null && place.administrativeArea!.isNotEmpty) {
          parts.add(place.administrativeArea!);
        }
        if (parts.isNotEmpty) {
          debugPrint('[LOC] Time to address (reverseGeocode): ${sw.elapsedMilliseconds}ms');
          return parts.join(', ');
        }
      }
    } catch (e) {
      debugPrint('[LOC] Reverse geocode error: $e');
    }
    return null;
  }
}
