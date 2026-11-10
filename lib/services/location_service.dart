import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import '../config/constants.dart';

class LocationData {
  final double? lat;
  final double? lng;
  final String? address;

  const LocationData({
    this.lat,
    this.lng,
    this.address,
  });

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

  /// Fetches current location. First tries last known position for instant response,
  /// then requests a fresh position with an 8-second timeout without blocking shutter (Part 3.2).
  static Future<LocationData> getCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationData();
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          return const LocationData();
        }
      }

      Position? position;
      // 1. Try last known position for fast UI display
      try {
        position = await Geolocator.getLastKnownPosition();
      } catch (_) {}

      // 2. Request fresh position with 8s timeout
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: AppConstants.locationTimeout,
          ),
        );
      } catch (e) {
        debugPrint('Location fresh fix timeout or error: $e');
      }

      if (position == null) {
        return const LocationData();
      }

      // 3. Try reverse geocoding if online (GPS works offline, but reverse geocoding needs network)
      String? address;
      try {
        final placemarks = await _geocoding.placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        ).timeout(const Duration(seconds: 4));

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
      } catch (e) {
        debugPrint('Reverse geocoding unavailable (likely offline): $e');
      }

      return LocationData(
        lat: position.latitude,
        lng: position.longitude,
        address: address,
      );
    } catch (e) {
      debugPrint('Location service error: $e');
      return const LocationData();
    }
  }

  /// Reverse geocodes given lat/lng to human-readable address. Returns null if offline/failed.
  static Future<String?> reverseGeocode(double lat, double lng) async {
    try {
      final placemarks = await _geocoding.placemarkFromCoordinates(lat, lng).timeout(const Duration(seconds: 6));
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
        if (parts.isNotEmpty) return parts.join(', ');
      }
    } catch (e) {
      debugPrint('Reverse geocode error: $e');
    }
    return null;
  }
}
