// ─────────────────────────────────────────
// Service: LocationServices
// Description: GPS permission handling and current-position fetch.
// Contains: requestPermission, getCurrentLocation
// ─────────────────────────────────────────

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:http/http.dart' as http;
import 'package:easy_localization/easy_localization.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/location/location_config.dart';

enum LocationPermissionStatus {
  unknown,
  granted,
  denied,
  deniedForever,
  serviceDisabled,
}

/// Location service that provides real-time GPS location for dish distance calculations.
/// Uses the device's current GPS position (not saved profile location) so dishes
/// are always sorted by proximity to the user's actual current location.
///
/// This is a singleton to ensure all widgets share the same GPS stream and location data.
class LocationService {
  // Singleton instance
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  // Current GPS position stored as Map for compatibility
  Map<String, dynamic>? _currentPosition;
  bool _isLoading = false;
  String _locationError = '';
  LocationPermissionStatus _permissionStatus = LocationPermissionStatus.unknown;
  bool _isLocationEnabled = true; // User preference for using location
  StreamSubscription<Position>? _positionSubscription;
  DateTime? _lastLocationUpdate;
  bool _isInitialized = false;

  // Active postal code, city, and country
  String _postalCode = '60385';
  String _city = 'Frankfurt';
  String _countryCode = 'DE';
  String _countryName = 'Germany';
  bool _isManualPostalCode = false;
  bool _hasResolvedCountry = false;

  // Multiple listeners support
  final List<VoidCallback> _listeners = [];

  /// Legacy single listener - kept for backward compatibility
  /// Prefer using addListener/removeListener for new code
  VoidCallback? onStateChanged;

  static bool isValidCoordinates(double? lat, double? lng) {
    return lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat >= -90.0 &&
        lat <= 90.0 &&
        lng >= -180.0 &&
        lng <= 180.0 &&
        (lat != 0.0 || lng != 0.0);
  }

  Map<String, dynamic>? get currentPosition => _currentPosition;
  bool get isLoading => _isLoading;
  bool get hasLocation {
    if (_currentPosition == null) return false;
    final lat = (_currentPosition!['latitude'] as num?)?.toDouble();
    final lng = (_currentPosition!['longitude'] as num?)?.toDouble();
    return isValidCoordinates(lat, lng);
  }
  String get locationError => _locationError;
  LocationPermissionStatus get permissionStatus => _permissionStatus;
  bool get isLocationEnabled => _isLocationEnabled;
  DateTime? get lastLocationUpdate => _lastLocationUpdate;
  bool get canRequestLocation =>
      _permissionStatus != LocationPermissionStatus.deniedForever;

  String get postalCode => _postalCode;
  String get city => _city;
  String get countryCode => _countryCode;
  String get countryName => _countryName;
  bool get isManualPostalCode => _isManualPostalCode;
  String get displayLocation {
    final parts = [
      if (_postalCode.trim().isNotEmpty) _postalCode.trim(),
      if (_city.trim().isNotEmpty &&
          _city.trim().toLowerCase() != _postalCode.trim().toLowerCase())
        _city.trim(),
    ];
    if (parts.isNotEmpty) return parts.join(' ');
    if (_countryName.trim().isNotEmpty) return _countryName.trim();
    return 'Select Location';
  }

  // SharedPreferences keys
  static const String _prefKeyLocationEnabled = 'location_enabled';
  static const String _prefKeyLastLat = 'last_latitude';
  static const String _prefKeyLastLng = 'last_longitude';
  static const String _prefKeyLastUpdate = 'last_location_update';
  static const String _prefKeyPostalCode = 'last_postal_code';
  static const String _prefKeyCity = 'last_city';
  static const String _prefKeyCountryCode = 'last_country_code';
  static const String _prefKeyCountryName = 'last_country_name';
  static const String _prefKeyIsManualPostal = 'is_manual_postal';
  static const String _prefKeyManualSetAt = 'manual_location_set_at';

  /// A manually chosen location is honoured for this long, then the app
  /// returns to live GPS so distances reflect where the user really is.
  static const Duration _manualLocationTtl = Duration(hours: 12);

  Future<void> _markManualNow(SharedPreferences prefs) async {
    await prefs.setString(
        _prefKeyManualSetAt, DateTime.now().toIso8601String());
  }

  /// Add a listener to be notified when location changes
  void addListener(VoidCallback listener) {
    if (!_listeners.contains(listener)) {
      _listeners.add(listener);
    }
  }

  /// Remove a listener
  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }

  // Cache for geocoded postal codes / cities -> coordinates (never caches failures forever)
  final Map<String, ({double lat, double lng})> _geocodeCache = {};
  final Map<String, DateTime> _failedGeocodeCooldown = {};
  final Set<String> _pendingGeocodes = {};

  /// Initialize location service: loads persisted preferences immediately and
  /// triggers GPS resolution (only requesting OS permission when requested).
  Future<void> init({bool requestPermission = false}) async {
    if (!_isInitialized) {
      _isInitialized = true;
      await _loadPreferences();
    }

    if (_isManualPostalCode) {
      if (!hasLocation && _postalCode.isNotEmpty) {
        await setManualPostalCode(_postalCode);
      }
      return;
    }

    if (_isLocationEnabled) {
      await getCurrentLocation(
        silent: true,
        requestPermissionIfDenied: requestPermission,
      );
    }
  }

  /// Dispose of location stream subscription
  /// Note: For singleton, this should rarely be called
  void dispose() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _listeners.clear();
    _isInitialized = false;
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isLocationEnabled = prefs.getBool(_prefKeyLocationEnabled) ?? true;
      _postalCode = prefs.getString(_prefKeyPostalCode) ?? '60385';
      _city = prefs.getString(_prefKeyCity) ?? 'Frankfurt';
      final savedCountryCode =
          normalizeCountryCode(prefs.getString(_prefKeyCountryCode));
      _countryCode = savedCountryCode;
      _countryName = prefs.getString(_prefKeyCountryName) ?? '';
      _isManualPostalCode = prefs.getBool(_prefKeyIsManualPostal) ?? false;
      if (_isManualPostalCode) {
        final setAt = DateTime.tryParse(
            prefs.getString(_prefKeyManualSetAt) ?? '');
        final expired = setAt == null ||
            DateTime.now().difference(setAt) > _manualLocationTtl;
        if (expired && _isLocationEnabled) {
          final permission = await Geolocator.checkPermission();
          final granted = permission == LocationPermission.always ||
              permission == LocationPermission.whileInUse;
          if (granted) {
            _isManualPostalCode = false;
            await prefs.setBool(_prefKeyIsManualPostal, false);
          }
        }
      }
      _hasResolvedCountry = savedCountryCode.isNotEmpty;

      // Load last known location as fallback (used until fresh GPS is obtained)
      final lastLat = prefs.getDouble(_prefKeyLastLat);
      final lastLng = prefs.getDouble(_prefKeyLastLng);
      final lastUpdateStr = prefs.getString(_prefKeyLastUpdate);

      if (isValidCoordinates(lastLat, lastLng)) {
        _currentPosition = {
          'latitude': lastLat!,
          'longitude': lastLng!,
          'timestamp': lastUpdateStr ?? DateTime.now().toIso8601String(),
          'isStale': true, // Mark as stale until we get fresh GPS
        };

        if (lastUpdateStr != null) {
          _lastLocationUpdate = DateTime.tryParse(lastUpdateStr);
        }
        if (_countryCode.isEmpty) {
          _countryCode = inferCountryCodeFromCoords(lastLat, lastLng);
          if (_countryCode.isNotEmpty) _hasResolvedCountry = true;
        }
      }
      if (_countryCode.isEmpty) {
        final savedCity = prefs.getString(_prefKeyCity);
        if (savedCity != null && savedCity.trim().isNotEmpty) {
          _countryCode = inferCountryCodeFromCity(savedCity);
          if (_countryCode.isNotEmpty) _hasResolvedCountry = true;
        }
      }
      if (_countryCode.isEmpty) {
        _countryCode = 'DE';
      }
      if (_countryName.isEmpty && _countryCode == 'DE') {
        _countryName = 'Germany';
      }
    } catch (e) {
      DebugHelper.logError('Error loading location preferences: $e');
    }
  }

  /// Save current location to preferences for quick startup next time
  Future<void> _saveLocationToPrefs(double lat, double lng) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefKeyLastLat, lat);
      await prefs.setDouble(_prefKeyLastLng, lng);
      await prefs.setString(
          _prefKeyLastUpdate, DateTime.now().toIso8601String());
    } catch (e) {
      DebugHelper.logError('Error saving location preferences: $e');
    }
  }

  Future<void> setLocationEnabled(bool enabled) async {
    _isLocationEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKeyLocationEnabled, enabled);

    if (enabled) {
      await getCurrentLocation();
      _startLocationUpdates();
    } else {
      _positionSubscription?.cancel();
      _positionSubscription = null;
      _currentPosition = null;
    }
    _notifyListeners();
  }

  /// Start listening for location updates in the background
  void _startLocationUpdates() {
    if (!_isLocationEnabled || _isManualPostalCode) return;

    // Cancel existing subscription
    _positionSubscription?.cancel();

    // Set up location settings for background updates
    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 50, // Update every 50 meters for accurate distance display
    );

    try {
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: locationSettings,
      ).listen(
        (Position position) {
          if (!_isLocationEnabled || _isManualPostalCode) return;
          _updatePosition(position);
        },
        onError: (error) {
          DebugHelper.logError('Location stream error: $error');
          // Don't clear position on stream error, keep last known
        },
      );
    } catch (e) {
      DebugHelper.logError('Error starting location updates: $e');
    }
  }

  /// Update position from GPS reading
  void _updatePosition(Position position, {bool isFromCache = false}) {
    if (!_isLocationEnabled || _isManualPostalCode) return;
    if (!isValidCoordinates(position.latitude, position.longitude)) return;

    _currentPosition = {
      'latitude': position.latitude,
      'longitude': position.longitude,
      'accuracy': position.accuracy,
      'altitude': position.altitude,
      'speed': position.speed,
      'timestamp': position.timestamp.toIso8601String(),
      'isStale': isFromCache,
    };
    _lastLocationUpdate = DateTime.now();
    _locationError = '';

    // Save to preferences for quick startup next time
    _saveLocationToPrefs(position.latitude, position.longitude);

    if (!_isManualPostalCode) {
      updateAddressFromCoordinates(position.latitude, position.longitude);
    }

    _notifyListeners();
  }

  /// Reverse geocode coordinates to update active postal code, city, and country
  Future<void> updateAddressFromCoordinates(
    double lat,
    double lng, {
    bool preserveManualPostal = false,
  }) async {
    if (!isValidCoordinates(lat, lng)) return;

    bool changed = false;
    bool gotPostal = false;
    bool gotCity = false;
    final previousCountryCode = _countryCode;
    final previousCity = _city;
    String nextCountryCode = '';
    String nextCountryName = '';

    // 1. Platform native reverse geocoder (fast when Google Play Services / iOS CoreLocation available)
    try {
      final placemarks = await geo.placemarkFromCoordinates(lat, lng);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        if (!preserveManualPostal &&
            p.postalCode != null &&
            p.postalCode!.trim().isNotEmpty) {
          _postalCode = p.postalCode!.trim();
          gotPostal = true;
          changed = true;
        }
        final cityCandidate =
            p.locality ?? p.subAdministrativeArea ?? p.administrativeArea;
        if (cityCandidate != null && cityCandidate.trim().isNotEmpty) {
          _city = cityCandidate.trim();
          gotCity = true;
          changed = true;
        }
        nextCountryCode = normalizeCountryCode(p.isoCountryCode);
        if (nextCountryCode.isEmpty) {
          nextCountryCode = normalizeCountryCode(p.country);
        }
        if (p.country != null && p.country!.trim().isNotEmpty) {
          nextCountryName = p.country!.trim();
        }
      }
    } catch (e) {
      DebugHelper.logError('Reverse geocoding error: $e');
    }

    // 2. Geoapify reverse geocoding fallback (accurate & fast without Play Services)
    if (nextCountryCode.isEmpty || (!gotPostal && !preserveManualPostal) || !gotCity) {
      try {
        final apiKey = await LocationConfig.geoapifyKey();
        if (apiKey.isNotEmpty) {
          final uri = Uri.https('api.geoapify.com', '/v1/geocode/reverse', {
            'lat': lat.toString(),
            'lon': lng.toString(),
            'format': 'json',
            'apiKey': apiKey,
          });
          final resp = await http.get(uri).timeout(const Duration(seconds: 5));
          if (resp.statusCode == 200) {
            final decoded = jsonDecode(resp.body);
            final results = decoded is Map<String, dynamic>
                ? decoded['results'] as List?
                : null;
            if (results != null && results.isNotEmpty) {
              final r = results.first as Map<String, dynamic>;
              if (nextCountryCode.isEmpty) {
                nextCountryCode =
                    normalizeCountryCode(r['country_code']?.toString());
              }
              if (nextCountryCode.isEmpty) {
                nextCountryCode = normalizeCountryCode(r['country']?.toString());
              }
              final geoCountry = r['country']?.toString().trim();
              if (nextCountryName.isEmpty &&
                  geoCountry != null &&
                  geoCountry.isNotEmpty) {
                nextCountryName = geoCountry;
              }
              final geoCity =
                  (r['city'] ?? r['town'] ?? r['village'] ?? r['county'] ?? r['state'])
                      ?.toString()
                      .trim();
              if (!gotCity && geoCity != null && geoCity.isNotEmpty) {
                _city = geoCity;
                gotCity = true;
                changed = true;
              }
              final geoPostcode = r['postcode']?.toString().trim();
              if (!preserveManualPostal &&
                  !gotPostal &&
                  geoPostcode != null &&
                  geoPostcode.isNotEmpty) {
                _postalCode = geoPostcode;
                gotPostal = true;
                changed = true;
              }
            }
          }
        }
      } catch (e) {
        DebugHelper.logError('Geoapify reverse geocoding error: $e');
      }
    }

    if (nextCountryCode.isEmpty) {
      nextCountryCode = inferCountryCodeFromCoords(lat, lng);
    }

    // 3. OpenStreetMap Nominatim reverse geocoding fallback
    if (nextCountryCode.isEmpty || (!gotPostal && !preserveManualPostal) || !gotCity) {
      try {
        final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
          'lat': lat.toString(),
          'lon': lng.toString(),
          'format': 'json',
          'addressdetails': '1',
        });
        final resp = await http.get(uri, headers: {
          'User-Agent': 'OdluaApp/1.0 (https://odlua.com)',
        }).timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body);
          if (decoded is Map<String, dynamic>) {
            final address = decoded['address'];
            if (address is Map<String, dynamic>) {
              if (nextCountryCode.isEmpty) {
                nextCountryCode =
                    normalizeCountryCode(address['country_code']?.toString());
              }
              if (nextCountryCode.isEmpty) {
                nextCountryCode =
                    normalizeCountryCode(address['country']?.toString());
              }
              final nomCountry = address['country']?.toString().trim();
              if (nextCountryName.isEmpty &&
                  nomCountry != null &&
                  nomCountry.isNotEmpty) {
                nextCountryName = nomCountry;
              }
              final nomCity = (address['city'] ??
                      address['town'] ??
                      address['village'] ??
                      address['municipality'] ??
                      address['county'] ??
                      address['state'])
                  ?.toString()
                  .trim();
              if (!gotCity && nomCity != null && nomCity.isNotEmpty) {
                _city = nomCity;
                gotCity = true;
                changed = true;
              }
              final nomPostcode = address['postcode']?.toString().trim();
              if (!preserveManualPostal &&
                  !gotPostal &&
                  nomPostcode != null &&
                  nomPostcode.isNotEmpty) {
                _postalCode = nomPostcode;
                gotPostal = true;
                changed = true;
              }
            }
          }
        }
      } catch (e) {
        DebugHelper.logError('Nominatim reverse geocoding error: $e');
      }
    }

    // Avoid keeping a stale postal code or city from another country/city if reverse lookup returned none
    if (!preserveManualPostal &&
        !gotPostal &&
        ((nextCountryCode.isNotEmpty && nextCountryCode != previousCountryCode) ||
            (gotCity && _city.toLowerCase() != previousCity.toLowerCase()))) {
      _postalCode = '';
      changed = true;
    }
    if (!gotCity &&
        nextCountryCode.isNotEmpty &&
        nextCountryCode != previousCountryCode) {
      _city = '';
      changed = true;
    }

    if (nextCountryCode.isNotEmpty) {
      _hasResolvedCountry = true;
      if (nextCountryCode != _countryCode) {
        _countryCode = nextCountryCode;
        changed = true;
      }
    }
    if (nextCountryName.isNotEmpty && nextCountryName != _countryName) {
      _countryName = nextCountryName;
      changed = true;
    }

    if (changed) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefKeyPostalCode, _postalCode);
        await prefs.setString(_prefKeyCity, _city);
        if (_countryCode.isNotEmpty) {
          await prefs.setString(_prefKeyCountryCode, _countryCode);
        }
        if (_countryName.isNotEmpty) {
          await prefs.setString(_prefKeyCountryName, _countryName);
        }
      } catch (_) {}
      _notifyListeners();
    }
  }

  String _countryNameForCode(String code) {
    switch (code.toUpperCase()) {
      case 'DE':
        return 'Germany';
      case 'DZ':
        return 'Algeria';
      case 'FR':
        return 'France';
      case 'AT':
        return 'Austria';
      case 'CH':
        return 'Switzerland';
      case 'MA':
        return 'Morocco';
      case 'TN':
        return 'Tunisia';
      case 'BE':
        return 'Belgium';
      case 'NL':
        return 'Netherlands';
      case 'ES':
        return 'Spain';
      case 'IT':
        return 'Italy';
      case 'TR':
        return 'Turkey';
      case 'GB':
        return 'United Kingdom';
      case 'US':
        return 'United States';
      default:
        return '';
    }
  }

  static const Duration _failedGeocodeRetryCooldown = Duration(seconds: 90);

  Future<({double lat, double lng})?> _searchGeoapify(
    String query, {
    String? cc,
    bool isNumericPostal = false,
  }) async {
    try {
      final apiKey = await LocationConfig.geoapifyKey();
      if (apiKey.isEmpty) return null;

      final params = <String, String>{
        'text': query,
        'format': 'json',
        'limit': '1',
        'apiKey': apiKey,
        if (isNumericPostal) 'type': 'postcode',
        if (cc != null && cc.isNotEmpty)
          'filter': 'countrycode:${cc.toLowerCase()}',
      };

      if ((cc == null || cc.isEmpty) && hasLocation) {
        final curLat = (_currentPosition!['latitude'] as num).toDouble();
        final curLng = (_currentPosition!['longitude'] as num).toDouble();
        params['bias'] = 'proximity:$curLng,$curLat';
      }

      final uri = Uri.https('api.geoapify.com', '/v1/geocode/search', params);
      final resp = await http.get(uri).timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        final results = decoded is Map<String, dynamic>
            ? decoded['results'] as List?
            : null;
        if (results != null && results.isNotEmpty) {
          final first = results.first as Map<String, dynamic>;
          final lat = (first['lat'] as num?)?.toDouble();
          final lng = (first['lon'] as num?)?.toDouble();
          if (isValidCoordinates(lat, lng)) {
            return (lat: lat!, lng: lng!);
          }
        }
      }
    } catch (e) {
      DebugHelper.logError('Geoapify forward geocoding error: $e');
    }
    return null;
  }

  /// Resolves a postal code or city query to coordinates using Geoapify,
  /// OpenStreetMap Nominatim, and platform geocoding fallback.
  Future<({double lat, double lng})?> resolveQueryCoordinates(
    String query, {
    String? countryCode,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return null;
    final normCountry = normalizeCountryCode(countryCode);
    final key = '${trimmed.toLowerCase()}|$normCountry';

    if (_geocodeCache.containsKey(key)) {
      return _geocodeCache[key];
    }

    final lastFailure = _failedGeocodeCooldown[key];
    if (lastFailure != null &&
        DateTime.now().difference(lastFailure) < _failedGeocodeRetryCooldown) {
      return null;
    }

    final isNumericPostal = RegExp(r'^\d{4,6}$').hasMatch(trimmed);
    final combinedMatch = RegExp(r'^(\d{4,6})\s+(.+)$').firstMatch(trimmed);

    Future<({double lat, double lng})?> searchNominatim({String? cc}) async {
      try {
        final countryLabel = cc != null && cc.isNotEmpty ? _countryNameForCode(cc) : '';
        final params = <String, String>{
          'format': 'json',
          'limit': '1',
          if (isNumericPostal)
            'postalcode': trimmed
          else if (combinedMatch != null) ...{
            'postalcode': combinedMatch.group(1)!,
            'city': combinedMatch.group(2)!.trim(),
          } else
            'q': countryLabel.isNotEmpty ? '$trimmed, $countryLabel' : trimmed,
          if (cc != null && cc.isNotEmpty) 'countrycodes': cc.toLowerCase(),
        };
        final uri = Uri.https('nominatim.openstreetmap.org', '/search', params);
        final resp = await http.get(uri, headers: {
          'User-Agent': 'OdluaApp/1.0 (https://odlua.com)',
        }).timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body);
          if (decoded is List && decoded.isNotEmpty) {
            final lat = double.tryParse(decoded.first['lat']?.toString() ?? '');
            final lng = double.tryParse(decoded.first['lon']?.toString() ?? '');
            if (isValidCoordinates(lat, lng)) {
              return (lat: lat!, lng: lng!);
            }
          }
        }
      } catch (e) {
        DebugHelper.logError('Nominatim geocoding error: $e');
      }
      return null;
    }

    ({double lat, double lng})? cacheAndReturn(({double lat, double lng}) res) {
      _failedGeocodeCooldown.remove(key);
      _geocodeCache[key] = res;
      return res;
    }

    // 1. If a countryCode is explicitly known, scope Geoapify & Nominatim to it
    if (normCountry.isNotEmpty) {
      final geoScoped = await _searchGeoapify(
        trimmed,
        cc: normCountry,
        isNumericPostal: isNumericPostal,
      );
      if (geoScoped != null) return cacheAndReturn(geoScoped);

      final nomScoped = await searchNominatim(cc: normCountry);
      if (nomScoped != null) return cacheAndReturn(nomScoped);

      final countryLabel = _countryNameForCode(normCountry);
      if (countryLabel.isNotEmpty) {
        try {
          final locations = await geo.locationFromAddress('$trimmed, $countryLabel');
          if (locations.isNotEmpty &&
              isValidCoordinates(
                  locations.first.latitude, locations.first.longitude)) {
            return cacheAndReturn((
              lat: locations.first.latitude,
              lng: locations.first.longitude,
            ));
          }
        } catch (_) {}
      }
      _failedGeocodeCooldown[key] = DateTime.now();
      return null;
    }

    // 2. No explicit country: if we have a resolved active country (from real GPS/saved addr),
    //    prefer Geoapify proximity-biased or active-country lookup first, then global.
    if (isNumericPostal && _hasResolvedCountry && _countryCode.isNotEmpty) {
      final geoLocal = await _searchGeoapify(
        trimmed,
        cc: _countryCode,
        isNumericPostal: true,
      );
      if (geoLocal != null) return cacheAndReturn(geoLocal);

      final nomLocal = await searchNominatim(cc: _countryCode);
      if (nomLocal != null) return cacheAndReturn(nomLocal);
    }

    final geoGlobal = await _searchGeoapify(
      trimmed,
      isNumericPostal: isNumericPostal,
    );
    if (geoGlobal != null) return cacheAndReturn(geoGlobal);

    final nomGlobal = await searchNominatim();
    if (nomGlobal != null) return cacheAndReturn(nomGlobal);

    // 3. Fallback: platform geocoding directly
    try {
      final locations = await geo.locationFromAddress(trimmed);
      if (locations.isNotEmpty &&
          isValidCoordinates(
              locations.first.latitude, locations.first.longitude)) {
        return cacheAndReturn((
          lat: locations.first.latitude,
          lng: locations.first.longitude,
        ));
      }
    } catch (_) {}

    _failedGeocodeCooldown[key] = DateTime.now();
    return null;
  }

  /// Geocodes a full address (street + house number + postal + city) to the
  /// most precise point available. Returns `precision`:
  ///  - 'street'  → building / street level (accurate to ~10-100 m)
  ///  - 'area'    → postal code / city centre only (can be off by km)
  /// Falls back to [resolveQueryCoordinates] for postal/city level.
  Future<({double lat, double lng, String precision})?> geocodeFullAddress({
    String? street,
    String? houseNumber,
    String? postalCode,
    required String city,
    String? countryCode,
  }) async {
    final cc = normalizeCountryCode(countryCode);
    final cleanStreet = (street ?? '').trim();
    final cleanNumber = (houseNumber ?? '').trim();
    final cleanPostal = (postalCode ?? '').trim();
    final cleanCity = city.trim();

    if (cleanStreet.isNotEmpty) {
      // 1. Geoapify structured search (best precision)
      try {
        final apiKey = await LocationConfig.geoapifyKey();
        if (apiKey.isNotEmpty) {
          final params = <String, String>{
            'street': cleanStreet,
            if (cleanNumber.isNotEmpty) 'housenumber': cleanNumber,
            if (cleanPostal.isNotEmpty) 'postcode': cleanPostal,
            if (cleanCity.isNotEmpty) 'city': cleanCity,
            if (cc.isNotEmpty) 'filter': 'countrycode:${cc.toLowerCase()}',
            'format': 'json',
            'limit': '1',
            'apiKey': apiKey,
          };
          final uri =
              Uri.https('api.geoapify.com', '/v1/geocode/search', params);
          final resp = await http.get(uri).timeout(const Duration(seconds: 6));
          if (resp.statusCode == 200) {
            final decoded = jsonDecode(resp.body);
            final results =
                decoded is Map<String, dynamic> ? decoded['results'] as List? : null;
            if (results != null && results.isNotEmpty) {
              final first = results.first as Map<String, dynamic>;
              final lat = (first['lat'] as num?)?.toDouble();
              final lng = (first['lon'] as num?)?.toDouble();
              final type = (first['result_type'] ?? '').toString();
              final isStreetLevel = type == 'building' ||
                  type == 'street' ||
                  type == 'amenity';
              if (isStreetLevel && isValidCoordinates(lat, lng)) {
                return (lat: lat!, lng: lng!, precision: 'street');
              }
            }
          }
        }
      } catch (e) {
        DebugHelper.logError('Geoapify full-address geocoding error: $e');
      }

      // 2. Nominatim structured search
      try {
        final params = <String, String>{
          'format': 'json',
          'limit': '1',
          'street': [cleanNumber, cleanStreet]
              .where((p) => p.isNotEmpty)
              .join(' '),
          if (cleanCity.isNotEmpty) 'city': cleanCity,
          if (cleanPostal.isNotEmpty) 'postalcode': cleanPostal,
          if (cc.isNotEmpty) 'countrycodes': cc.toLowerCase(),
        };
        final uri = Uri.https('nominatim.openstreetmap.org', '/search', params);
        final resp = await http.get(uri, headers: {
          'User-Agent': 'OdluaApp/1.0 (https://odlua.com)',
        }).timeout(const Duration(seconds: 6));
        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body);
          if (decoded is List && decoded.isNotEmpty) {
            final lat = double.tryParse(decoded.first['lat']?.toString() ?? '');
            final lng = double.tryParse(decoded.first['lon']?.toString() ?? '');
            if (isValidCoordinates(lat, lng)) {
              return (lat: lat!, lng: lng!, precision: 'street');
            }
          }
        }
      } catch (e) {
        DebugHelper.logError('Nominatim full-address geocoding error: $e');
      }
    }

    // 3. Postal code / city centre (approximate)
    final fallbackQuery = [
      if (cleanPostal.isNotEmpty) cleanPostal,
      if (cleanCity.isNotEmpty) cleanCity,
    ].join(' ');
    if (fallbackQuery.isEmpty) return null;
    final area = await resolveQueryCoordinates(fallbackQuery, countryCode: cc);
    if (area == null) return null;
    return (lat: area.lat, lng: area.lng, precision: 'area');
  }

  /// Synchronously returns cached coordinates for a dish's postal/city fallback,
  /// or triggers a background geocode lookup and notifies listeners once ready.
  ({double lat, double lng})? getOrResolvePostalCoordinates(
    String? postalCode,
    String? city, {
    String? countryCode,
  }) {
    final query = [
      if (postalCode != null && postalCode.trim().isNotEmpty) postalCode.trim(),
      if (city != null && city.trim().isNotEmpty) city.trim(),
    ].join(' ');
    if (query.isEmpty) return null;

    final normCountry = normalizeCountryCode(countryCode);
    final key = '${query.toLowerCase()}|$normCountry';
    if (_geocodeCache.containsKey(key)) {
      return _geocodeCache[key];
    }

    final lastFailure = _failedGeocodeCooldown[key];
    if (lastFailure != null &&
        DateTime.now().difference(lastFailure) < _failedGeocodeRetryCooldown) {
      return null;
    }

    if (!_pendingGeocodes.contains(key)) {
      _pendingGeocodes.add(key);
      resolveQueryCoordinates(query, countryCode: normCountry).then((res) {
        _pendingGeocodes.remove(key);
        if (res != null) {
          _notifyListeners();
        }
      });
    }
    return null;
  }

  /// Manually set postal code or city and resolve real coordinates accurately
  Future<bool> setManualPostalCode(String postalCode) async {
    final cleanCode = postalCode.trim();
    if (cleanCode.isEmpty) return false;

    final resolved = await resolveQueryCoordinates(cleanCode);
    if (resolved == null || !isValidCoordinates(resolved.lat, resolved.lng)) {
      return false;
    }

    await _positionSubscription?.cancel();
    _positionSubscription = null;

    final looksLikePostal = RegExp(r'^\d[\d\s-]{2,9}$').hasMatch(cleanCode);
    if (looksLikePostal) {
      _postalCode = cleanCode;
      _city = '';
    } else {
      _postalCode = '';
      _city = cleanCode;
    }

    _isManualPostalCode = true;
    _locationError = '';
    _currentPosition = {
      'latitude': resolved.lat,
      'longitude': resolved.lng,
      'accuracy': 100.0,
      'altitude': 0.0,
      'speed': 0.0,
      'timestamp': DateTime.now().toIso8601String(),
      'isStale': false,
      'isManual': true,
    };

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyPostalCode, _postalCode);
    await prefs.setString(_prefKeyCity, _city);
    await prefs.setBool(_prefKeyIsManualPostal, true);
    await _markManualNow(prefs);
    await _saveLocationToPrefs(resolved.lat, resolved.lng);
    await updateAddressFromCoordinates(
      resolved.lat,
      resolved.lng,
      preserveManualPostal: looksLikePostal,
    );

    _notifyListeners();
    return true;
  }

  /// Selects a saved address from Settings/Profile with its exact stored coordinates.
  Future<void> setSavedLocation({
    required double lat,
    required double lng,
    String postalCode = '',
    required String city,
    String? countryCode,
    String? countryName,
  }) async {
    await _positionSubscription?.cancel();
    _positionSubscription = null;

    double resolvedLat = lat;
    double resolvedLng = lng;
    String normCode = normalizeCountryCode(
      countryCode?.isNotEmpty == true ? countryCode : countryName,
    );

    if (!isValidCoordinates(resolvedLat, resolvedLng)) {
      final fallbackQuery = [
        if (postalCode.trim().isNotEmpty) postalCode.trim(),
        if (city.trim().isNotEmpty) city.trim(),
      ].join(' ');
      final resolved = await resolveQueryCoordinates(
        fallbackQuery,
        countryCode: normCode,
      );
      if (resolved != null) {
        resolvedLat = resolved.lat;
        resolvedLng = resolved.lng;
      }
    }

    if (normCode.isEmpty && isValidCoordinates(resolvedLat, resolvedLng)) {
      normCode = inferCountryCodeFromCoords(resolvedLat, resolvedLng);
    }
    if (normCode.isEmpty) {
      normCode = inferCountryCodeFromCity(city);
    }

    _postalCode = postalCode.trim();
    _city = city.trim();
    if (normCode.isNotEmpty) {
      _countryCode = normCode;
      _hasResolvedCountry = true;
    }
    final nextCountryName = (countryName ?? '').trim();
    if (nextCountryName.isNotEmpty) {
      _countryName = nextCountryName;
    } else if (_countryCode.isNotEmpty) {
      final mapped = _countryNameForCode(_countryCode);
      if (mapped.isNotEmpty) _countryName = mapped;
    }

    _isManualPostalCode = true;
    _locationError = '';
    if (isValidCoordinates(resolvedLat, resolvedLng)) {
      _currentPosition = {
        'latitude': resolvedLat,
        'longitude': resolvedLng,
        'accuracy': 25.0,
        'altitude': 0.0,
        'speed': 0.0,
        'timestamp': DateTime.now().toIso8601String(),
        'isStale': false,
        'isManual': true,
      };
      await _saveLocationToPrefs(resolvedLat, resolvedLng);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKeyPostalCode, _postalCode);
      await prefs.setString(_prefKeyCity, _city);
      if (_countryCode.isNotEmpty) {
        await prefs.setString(_prefKeyCountryCode, _countryCode);
      }
      if (_countryName.isNotEmpty) {
        await prefs.setString(_prefKeyCountryName, _countryName);
      }
      await prefs.setBool(_prefKeyIsManualPostal, true);
      await _markManualNow(prefs);
    } catch (e) {
      DebugHelper.logError('Error persisting saved location: $e');
    }

    _notifyListeners();
  }

  /// Switch back to live GPS location
  Future<void> switchToGpsLocation() async {
    _isManualPostalCode = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKeyIsManualPostal, false);
    await getCurrentLocation();
  }

  /// Get fresh GPS position in background (doesn't block UI)
  Future<void> _getFreshPositionInBackground() async {
    if (!_isLocationEnabled || _isManualPostalCode) return;
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (!_isLocationEnabled || _isManualPostalCode) return;

      _updatePosition(position);
      _startLocationUpdates();
    } catch (e) {
      if (!_isLocationEnabled || _isManualPostalCode) return;
      DebugHelper.logError('High-accuracy GPS refresh failed, trying balanced: $e');
      try {
        final fallbackPos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 6),
          ),
        );
        if (!_isLocationEnabled || _isManualPostalCode) return;
        _updatePosition(fallbackPos);
      } catch (_) {}
      if (!_isLocationEnabled || _isManualPostalCode) return;
      _startLocationUpdates();
    }
  }

  void _notifyListeners() {
    void doNotify() {
      // Notify legacy single listener
      onStateChanged?.call();

      // Notify all registered listeners
      for (final listener in List.from(_listeners)) {
        try {
          listener();
        } catch (e) {
          DebugHelper.logError('Error notifying location listener: $e');
        }
      }
    }

    if (WidgetsBinding.instance.schedulerPhase != SchedulerPhase.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) => doNotify());
    } else {
      doNotify();
    }
  }

  Future<void> refreshLocation() async {
    await getCurrentLocation();
  }

  Future<LocationPermissionStatus> checkPermissionStatus() async {
    try {
      // Check if location services are enabled
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _permissionStatus = LocationPermissionStatus.serviceDisabled;
        return _permissionStatus;
      }

      // Check permission status
      final permission = await Geolocator.checkPermission();
      _permissionStatus = _mapGeolocatorPermission(permission);
      return _permissionStatus;
    } catch (e) {
      DebugHelper.logError('Error checking permission status: $e');
      return LocationPermissionStatus.unknown;
    }
  }

  /// Map Geolocator permission to our enum
  LocationPermissionStatus _mapGeolocatorPermission(
      LocationPermission permission) {
    switch (permission) {
      case LocationPermission.always:
      case LocationPermission.whileInUse:
        return LocationPermissionStatus.granted;
      case LocationPermission.denied:
        return LocationPermissionStatus.denied;
      case LocationPermission.deniedForever:
        return LocationPermissionStatus.deniedForever;
      case LocationPermission.unableToDetermine:
        return LocationPermissionStatus.unknown;
    }
  }

  Future<bool> requestPermission() async {
    try {
      // First check if location services are enabled
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _permissionStatus = LocationPermissionStatus.serviceDisabled;
        _locationError = 'location_services_disabled'.tr();
        return false;
      }

      // Check current permission
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        // Request permission
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        _permissionStatus = LocationPermissionStatus.denied;
        _locationError = 'location_permission_denied'.tr();
        return false;
      } else if (permission == LocationPermission.deniedForever) {
        _permissionStatus = LocationPermissionStatus.deniedForever;
        _locationError = 'location_permission_permanently_denied'.tr();
        return false;
      }

      _permissionStatus = LocationPermissionStatus.granted;
      return true;
    } catch (e) {
      DebugHelper.logError('Error requesting permission: $e');
      return false;
    }
  }

  Future<void> openLocationSettings() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (e) {
      DebugHelper.logError('Error opening location settings: $e');
    }
  }

  Future<void> openAppSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (e) {
      DebugHelper.logError('Error opening app settings: $e');
    }
  }

  /// Fetches the user's GPS position using a fast-path / slow-path strategy.
  ///
  /// Fast path: returns instantly from [Geolocator.getLastKnownPosition],
  /// then refreshes in background via [_getFreshPositionInBackground].
  /// Slow path (no cache): calls [Geolocator.getCurrentPosition] with an 8 s
  /// timeout, then starts continuous 500 m distance-filter updates.
  ///
  /// [silent] = true suppresses loading state (used for background refreshes).
  Future<void> getCurrentLocation({
    bool silent = false,
    bool requestPermissionIfDenied = true,
  }) async {
    if (!_isLocationEnabled || _isManualPostalCode) {
      return;
    }

    try {
      if (!silent) {
        _isLoading = true;
        _locationError = '';
        _notifyListeners();
      }

      // Check if location services are enabled
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!_isLocationEnabled || _isManualPostalCode) {
        _isLoading = false;
        return;
      }
      if (!serviceEnabled) {
        _permissionStatus = LocationPermissionStatus.serviceDisabled;
        _locationError = 'location_services_disabled'.tr();
        _isLoading = false;
        await _loadCachedPositionFallback();
        if (!hasLocation && _postalCode.isNotEmpty) {
          final fallbackQuery =
              '$_postalCode ${_city.trim()}'.trim();
          final resolved = await resolveQueryCoordinates(
            fallbackQuery,
            countryCode: _countryCode,
          );
          if (resolved != null && !_isManualPostalCode) {
            _currentPosition = {
              'latitude': resolved.lat,
              'longitude': resolved.lng,
              'accuracy': 500.0,
              'timestamp': DateTime.now().toIso8601String(),
              'isStale': true,
            };
          }
        }
        _notifyListeners();
        return;
      }

      // Check and request permission if needed
      LocationPermission permission = await Geolocator.checkPermission();
      if (!_isLocationEnabled || _isManualPostalCode) {
        _isLoading = false;
        return;
      }

      if (permission == LocationPermission.denied) {
        if (!requestPermissionIfDenied) {
          _permissionStatus = LocationPermissionStatus.denied;
          _isLoading = false;
          await _loadCachedPositionFallback();
          return;
        }
        permission = await Geolocator.requestPermission();
        if (!_isLocationEnabled || _isManualPostalCode) {
          _isLoading = false;
          return;
        }
        if (permission == LocationPermission.denied) {
          _permissionStatus = LocationPermissionStatus.denied;
          _locationError = 'location_permission_required'.tr();
          _isLoading = false;
          await _loadCachedPositionFallback();
          _notifyListeners();
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _permissionStatus = LocationPermissionStatus.deniedForever;
        _locationError = 'location_permission_permanently_denied'.tr();
        _isLoading = false;
        await _loadCachedPositionFallback();
        _notifyListeners();
        return;
      }

      _permissionStatus = LocationPermissionStatus.granted;

      // FAST PATH: Try to get last known position first (instant)
      try {
        final lastKnown = await Geolocator.getLastKnownPosition();
        if (!_isLocationEnabled || _isManualPostalCode) {
          _isLoading = false;
          return;
        }
        if (lastKnown != null &&
            isValidCoordinates(lastKnown.latitude, lastKnown.longitude)) {
          _updatePosition(lastKnown, isFromCache: true);
          _isLoading = false;
          _notifyListeners();

          // Continue to get high-accuracy fresh position in background
          _getFreshPositionInBackground();
          return;
        }
      } catch (e) {
        DebugHelper.logError('Could not get last known position: $e');
      }

      // SLOW PATH: Get current position from GPS (high accuracy first, medium fallback)
      Position position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        ).timeout(
          const Duration(seconds: 11),
          onTimeout: () => throw TimeoutException('High accuracy GPS timed out'),
        );
      } catch (_) {
        if (!_isLocationEnabled || _isManualPostalCode) {
          _isLoading = false;
          return;
        }
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 6),
          ),
        ).timeout(
          const Duration(seconds: 8),
          onTimeout: () => throw TimeoutException('Location request timed out'),
        );
      }

      if (!_isLocationEnabled || _isManualPostalCode) {
        _isLoading = false;
        return;
      }

      // Update position
      _updatePosition(position);

      // Start continuous updates
      _startLocationUpdates();

      _isLoading = false;
      _notifyListeners();
    } on TimeoutException {
      _isLoading = false;
      if (_isManualPostalCode) return;
      _locationError = 'location_timeout'.tr();
      await _loadCachedPositionFallback();
      _notifyListeners();
    } catch (e) {
      _isLoading = false;
      if (_isManualPostalCode) return;
      _locationError = 'failed_to_get_location'.tr();
      DebugHelper.logError('Location error: $e');
      await _loadCachedPositionFallback();
      _notifyListeners();
    }
  }

  /// Load cached position as fallback when GPS fails
  Future<void> _loadCachedPositionFallback() async {
    if (_isManualPostalCode) return;
    if (_currentPosition != null && _currentPosition!['isStale'] != true) {
      return; // Already have a fresh position
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final lat = prefs.getDouble(_prefKeyLastLat);
      final lng = prefs.getDouble(_prefKeyLastLng);

      if (isValidCoordinates(lat, lng)) {
        _currentPosition = {
          'latitude': lat!,
          'longitude': lng!,
          'timestamp': DateTime.now().toIso8601String(),
          'isStale': true,
        };
        _notifyListeners();
      }
    } catch (e) {
      DebugHelper.logError('Error loading cached position fallback: $e');
    }
  }

  String getPermissionStatusMessage() {
    switch (_permissionStatus) {
      case LocationPermissionStatus.granted:
        return 'location_permission_granted'.tr();
      case LocationPermissionStatus.denied:
        return 'location_permission_denied'.tr();
      case LocationPermissionStatus.deniedForever:
        return 'location_permission_permanently_denied'.tr();
      case LocationPermissionStatus.serviceDisabled:
        return 'location_services_disabled'.tr();
      default:
        return 'location_status_unknown'.tr();
    }
  }

  /// Calculate distance between two coordinates in kilometers
  /// Uses Geolocator's built-in distance calculation (Vincenty formula)
  double calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    try {
      // Geolocator.distanceBetween returns distance in meters
      final distanceInMeters =
          Geolocator.distanceBetween(lat1, lon1, lat2, lon2);
      return distanceInMeters / 1000; // Convert to kilometers
    } catch (e) {
      DebugHelper.logError('Error calculating distance: $e');
      // Fallback to manual Haversine calculation
      return _calculateDistanceHaversine(lat1, lon1, lat2, lon2);
    }
  }

  /// Fallback Haversine formula for distance calculation
  double _calculateDistanceHaversine(
      double lat1, double lon1, double lat2, double lon2) {
    const double earthRadius = 6371; // km

    double dLat = _degreesToRadians(lat2 - lat1);
    double dLon = _degreesToRadians(lon2 - lon1);

    double a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_degreesToRadians(lat1)) *
            cos(_degreesToRadians(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);

    double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadius * c;
  }

  double _degreesToRadians(double degrees) {
    return degrees * pi / 180;
  }

  /// Formats a distance in km. When [approximate] is true (the target only has
  /// postal-code / city-centre coordinates) we avoid false precision.
  String formatDistance(double distance, {bool approximate = false}) {
    if (distance < 0) return 'unknown'.tr();
    if (approximate) {
      if (distance < 2) return '< 2 km';
      return '${distance.round()} km';
    }
    if (distance < 1) {
      final meters = ((distance * 1000) / 10).round() * 10;
      return '${meters < 50 ? 50 : meters} m';
    }
    if (distance < 10) return '${distance.toStringAsFixed(1)} km';
    return '${distance.toStringAsFixed(0)} km';
  }

  /// Get distance from current position to a target location
  /// Returns -1 if current position or target coordinates are unavailable/invalid
  double getDistanceToLocation(double targetLat, double targetLng) {
    if (!isValidCoordinates(targetLat, targetLng)) return -1;
    if (_currentPosition == null) return -1;

    final lat = (_currentPosition!['latitude'] as num?)?.toDouble();
    final lng = (_currentPosition!['longitude'] as num?)?.toDouble();

    if (!isValidCoordinates(lat, lng)) return -1;

    return calculateDistance(lat!, lng!, targetLat, targetLng);
  }

  /// Estimates distance to a dish or seller using exact coordinates when
  /// available, or resolved postal code / city coordinates when omitted.
  double getDistanceToTarget({
    double? lat,
    double? lng,
    String? postalCode,
    String? city,
    String? countryCode,
  }) {
    if (!hasLocation) return -1;
    if (isValidCoordinates(lat, lng)) {
      return getDistanceToLocation(lat!, lng!);
    }
    final resolved = getOrResolvePostalCoordinates(
      postalCode,
      city,
      countryCode: countryCode,
    );
    if (resolved != null) {
      return getDistanceToLocation(resolved.lat, resolved.lng);
    }
    return -1;
  }

  /// Check if current position is fresh (not stale/cached)
  bool get hasValidFreshLocation {
    if (_currentPosition == null) return false;
    if (_currentPosition!['isStale'] == true) return false;

    final lat = (_currentPosition!['latitude'] as num?)?.toDouble();
    final lng = (_currentPosition!['longitude'] as num?)?.toDouble();

    return isValidCoordinates(lat, lng);
  }

  static const Map<String, String> _countryAliases = {
    'germany': 'DE',
    'deutschland': 'DE',
    'allemagne': 'DE',
    'ألمانيا': 'DE',
    'المانيا': 'DE',
    'algeria': 'DZ',
    'algerie': 'DZ',
    'algérie': 'DZ',
    'algerien': 'DZ',
    'الجزائر': 'DZ',
    'france': 'FR',
    'frankreich': 'FR',
    'فرنسا': 'FR',
    'austria': 'AT',
    'österreich': 'AT',
    'osterreich': 'AT',
    'autriche': 'AT',
    'switzerland': 'CH',
    'schweiz': 'CH',
    'suisse': 'CH',
    'morocco': 'MA',
    'maroc': 'MA',
    'marokko': 'MA',
    'المغرب': 'MA',
    'tunisia': 'TN',
    'tunisie': 'TN',
    'tunesien': 'TN',
    'تونس': 'TN',
    'belgium': 'BE',
    'belgique': 'BE',
    'belgien': 'BE',
    'netherlands': 'NL',
    'nederland': 'NL',
    'niederlande': 'NL',
    'spain': 'ES',
    'españa': 'ES',
    'espana': 'ES',
    'spanien': 'ES',
    'italy': 'IT',
    'italia': 'IT',
    'italien': 'IT',
    'turkey': 'TR',
    'türkiye': 'TR',
    'turkiye': 'TR',
    'türkei': 'TR',
    'united kingdom': 'GB',
    'uk': 'GB',
    'great britain': 'GB',
    'england': 'GB',
    'united states': 'US',
    'united states of america': 'US',
    'usa': 'US',
  };

  /// Normalizes an ISO country code or localized country name to uppercase ISO-2.
  static String normalizeCountryCode(String? raw) {
    if (raw == null) return '';
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return '';
    if (RegExp(r'^[a-zA-Z]{2}$').hasMatch(cleaned)) {
      final upper = cleaned.toUpperCase();
      return upper == 'UK' ? 'GB' : upper;
    }
    return _countryAliases[cleaned.toLowerCase()] ?? '';
  }

  /// Coarse coordinate bounding-box inference for legacy records lacking country metadata.
  static String inferCountryCodeFromCoords(double? lat, double? lng) {
    if (lat == null || lng == null || (lat == 0.0 && lng == 0.0)) return '';
    // Algeria (covers Algiers, Oran, Constantine, Annaba, Setif, Tlemcen, Bejaia, Sahara)
    if (lat >= 18.9 &&
        lat <= 37.2 &&
        lng >= -2.2 &&
        lng <= 8.7 &&
        !(lat >= 36.0 && lng < -1.0)) {
      return 'DZ';
    }
    // Tunisia
    if (lat >= 30.2 && lat <= 37.5 && lng > 8.7 && lng <= 11.7) {
      return 'TN';
    }
    // Morocco
    if (lat >= 27.6 && lat <= 35.95 && lng >= -13.2 && lng < -2.2) {
      return 'MA';
    }
    // Germany
    if (lat >= 47.55 && lat <= 55.06 && lng >= 6.0 && lng <= 15.05) {
      return 'DE';
    }
    // France
    if (lat >= 41.3 && lat <= 51.1 && lng >= -5.2 && lng < 6.0) {
      return 'FR';
    }
    return '';
  }

  /// Infers uppercase ISO-2 country code from well-known city names when coords/country are missing.
  static String inferCountryCodeFromCity(String? city) {
    if (city == null) return '';
    final lower = city.trim().toLowerCase();
    if (lower.isEmpty) return '';

    const germanCities = [
      'frankfurt',
      'berlin',
      'münchen',
      'munich',
      'hamburg',
      'köln',
      'cologne',
      'düsseldorf',
      'stuttgart',
      'dortmund',
      'essen',
      'leipzig',
      'bremen',
      'dresden',
      'hannover',
      'nürnberg',
      'nuremberg',
      'offenbach',
      'mainz',
      'wiesbaden',
      'darmstadt',
      'mannheim',
      'bonn',
      'karlsruhe',
      'augsburg',
      'aachen',
      'bad homburg',
      'eschborn',
    ];
    for (final c in germanCities) {
      if (lower.contains(c)) return 'DE';
    }

    const algerianCities = [
      'algiers',
      'alger',
      'الجزائر',
      'oran',
      'وهران',
      'constantine',
      'قسنطينة',
      'annaba',
      'عنابة',
      'blida',
      'البليدة',
      'setif',
      'sétif',
      'سطيف',
      'batna',
      'باتنة',
      'tlemcen',
      'تلمسان',
      'bejaia',
      'béjaïa',
      'بجاية',
      'tizi ouzou',
      'تيزي وزو',
      'biskra',
      'بسكرة',
      'skikda',
      'سكيكدة',
      'chlef',
      'الشلف',
      'mostaganem',
      'مستغانم',
      'sidi bel abbes',
      'djelfa',
      'jijel',
      'msila',
      'tiaret',
      'ouargla',
      'ghardaia',
      'boumerdes',
      'tipaza',
      'medea',
    ];
    for (final c in algerianCities) {
      if (lower.contains(c)) return 'DZ';
    }

    const frenchCities = [
      'paris',
      'lyon',
      'marseille',
      'toulouse',
      'nice',
      'nantes',
      'montpellier',
      'bordeaux',
      'lille',
      'rennes',
      'reims',
      'strasbourg',
    ];
    for (final c in frenchCities) {
      if (lower.contains(c)) return 'FR';
    }

    return '';
  }
}
