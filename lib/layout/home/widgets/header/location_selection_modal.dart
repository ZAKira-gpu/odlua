// ─────────────────────────────────────────
// Widget: LocationSelectionModal
// Description: Modal bottom sheet allowing users to switch between
//              GPS location, saved addresses from Settings, and manual postal code entry.
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/layout/profile/saved_addresses.dart';
import 'package:odlua/utils/constants/image_strings.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class _SavedAddressItem {
  final String id;
  final String city;
  final String postalCode;
  final String country;
  final String countryCode;
  final String formattedAddress;
  final double latitude;
  final double longitude;
  final bool isPrimary;

  const _SavedAddressItem({
    required this.id,
    required this.city,
    required this.postalCode,
    required this.country,
    required this.countryCode,
    required this.formattedAddress,
    required this.latitude,
    required this.longitude,
    required this.isPrimary,
  });

  String get displayTitle {
    final parts = [
      if (postalCode.trim().isNotEmpty) postalCode.trim(),
      if (city.trim().isNotEmpty) city.trim(),
    ];
    if (parts.isNotEmpty) return parts.join(' ');
    if (formattedAddress.trim().isNotEmpty) return formattedAddress.trim();
    return country.trim().isNotEmpty ? country.trim() : 'Saved location';
  }

  String get displaySubtitle {
    if (formattedAddress.trim().isNotEmpty &&
        formattedAddress.trim().toLowerCase() != displayTitle.toLowerCase()) {
      return formattedAddress.trim();
    }
    return country.trim();
  }
}

class LocationSelectionModal extends StatefulWidget {
  const LocationSelectionModal({super.key});

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const LocationSelectionModal(),
    );
  }

  @override
  State<LocationSelectionModal> createState() => _LocationSelectionModalState();
}

class _LocationSelectionModalState extends State<LocationSelectionModal> {
  final LocationService _locationService = LocationService();
  late TextEditingController _postalController;
  bool _showManualInput = false;
  bool _isSubmitting = false;
  bool _isLoadingSavedAddresses = true;
  List<_SavedAddressItem> _savedAddresses = [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _postalController = TextEditingController(text: _locationService.postalCode);
    _showManualInput = _locationService.isManualPostalCode;
    _loadSavedAddresses();
  }

  @override
  void dispose() {
    _postalController.dispose();
    super.dispose();
  }

  static double? _parseCoord(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  _SavedAddressItem? _parseAddressMap(
    Map<String, dynamic> map, {
    required String id,
    bool forcePrimary = false,
  }) {
    final coordsRaw = map['coordinates'];
    double? lat;
    double? lng;
    if (coordsRaw is GeoPoint) {
      lat = coordsRaw.latitude;
      lng = coordsRaw.longitude;
    } else if (coordsRaw is Map) {
      lat = _parseCoord(coordsRaw['latitude'] ?? coordsRaw['lat']);
      lng = _parseCoord(coordsRaw['longitude'] ?? coordsRaw['lng']);
    }
    lat ??= _parseCoord(map['latitude'] ?? map['lat']);
    lng ??= _parseCoord(map['longitude'] ?? map['lng']);

    final city = (map['city'] ?? '').toString().trim();
    final postalCode =
        (map['postalCode'] ?? map['postal_code'] ?? map['postcode'] ?? '')
            .toString()
            .trim();
    final country = (map['country'] ?? '').toString().trim();
    final countryCode = LocationService.normalizeCountryCode(
      (map['countryCode'] ?? map['country_code'] ?? country).toString(),
    );
    final formattedAddress = (map['formattedAddress'] ?? '').toString().trim();

    final hasValidCoords = lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        (lat != 0.0 || lng != 0.0);
    if (!hasValidCoords && city.isEmpty && postalCode.isEmpty) {
      return null;
    }

    return _SavedAddressItem(
      id: id,
      city: city,
      postalCode: postalCode,
      country: country,
      countryCode: countryCode,
      formattedAddress: formattedAddress,
      latitude: hasValidCoords ? lat : 0.0,
      longitude: hasValidCoords ? lng : 0.0,
      isPrimary: forcePrimary || map['isPrimary'] == true,
    );
  }

  Future<void> _loadSavedAddresses() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _isLoadingSavedAddresses = false);
      return;
    }

    try {
      final results = <_SavedAddressItem>[];

      final subSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('saved_addresses')
          .get();

      for (final doc in subSnapshot.docs) {
        final item = _parseAddressMap(doc.data(), id: doc.id);
        if (item != null) results.add(item);
      }

      // Also check primary address stored directly on users/{uid}
      final userDoc =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final userData = userDoc.data();
      if (userData != null) {
        _SavedAddressItem? userItem;
        if (userData['pickupAddress'] is Map) {
          userItem = _parseAddressMap(
            Map<String, dynamic>.from(userData['pickupAddress'] as Map),
            id: 'profile_pickup',
            forcePrimary: true,
          );
        } else if (userData['exactLocation'] is Map) {
          userItem = _parseAddressMap(
            Map<String, dynamic>.from(userData['exactLocation'] as Map),
            id: 'profile_exact',
            forcePrimary: true,
          );
        }
        userItem ??= _parseAddressMap(
          userData,
          id: 'profile_primary',
          forcePrimary: true,
        );

        if (userItem != null) {
          final alreadyIncluded = results.any((r) {
            final sameCity =
                r.city.toLowerCase() == userItem!.city.toLowerCase();
            final samePostal =
                r.postalCode.toLowerCase() == userItem.postalCode.toLowerCase();
            final closeCoords = (r.latitude != 0.0 || r.longitude != 0.0) &&
                (userItem.latitude != 0.0 || userItem.longitude != 0.0) &&
                (r.latitude - userItem.latitude).abs() < 0.002 &&
                (r.longitude - userItem.longitude).abs() < 0.002;
            return closeCoords || (sameCity && samePostal);
          });
          if (!alreadyIncluded) {
            results.insert(0, userItem);
          }
        }
      }

      results.sort((a, b) {
        if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
        return a.displayTitle.compareTo(b.displayTitle);
      });

      if (mounted) {
        setState(() {
          _savedAddresses = results;
          _isLoadingSavedAddresses = false;
        });
      }
    } catch (e) {
      DebugHelper.logError('Error loading saved addresses in modal: $e');
      if (mounted) {
        setState(() => _isLoadingSavedAddresses = false);
      }
    }
  }

  bool _isSavedAddressActive(_SavedAddressItem item) {
    if (!_locationService.isManualPostalCode) return false;
    final pos = _locationService.currentPosition;
    final activeLat = (pos?['latitude'] as num?)?.toDouble();
    final activeLng = (pos?['longitude'] as num?)?.toDouble();
    if (activeLat != null &&
        activeLng != null &&
        (item.latitude != 0.0 || item.longitude != 0.0)) {
      if ((activeLat - item.latitude).abs() < 0.002 &&
          (activeLng - item.longitude).abs() < 0.002) {
        return true;
      }
    }
    return item.city.isNotEmpty &&
        item.city.toLowerCase() == _locationService.city.trim().toLowerCase() &&
        item.postalCode.toLowerCase() ==
            _locationService.postalCode.trim().toLowerCase();
  }

  Future<void> _selectGps() async {
    setState(() => _isSubmitting = true);
    await _locationService.switchToGpsLocation();
    if (mounted) {
      setState(() => _isSubmitting = false);
      Navigator.pop(context, true);
    }
  }

  Future<void> _selectSavedAddress(_SavedAddressItem item) async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    await _locationService.setSavedLocation(
      lat: item.latitude,
      lng: item.longitude,
      postalCode: item.postalCode,
      city: item.city,
      countryCode: item.countryCode,
      countryName: item.country,
    );

    if (mounted) {
      setState(() => _isSubmitting = false);
      Navigator.pop(context, true);
    }
  }

  Future<void> _openSavedAddressesScreen() async {
    setState(() => _isLoadingSavedAddresses = true);
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SavedAddressesScreen()),
    );
    if (mounted) {
      await _loadSavedAddresses();
    }
  }

  Future<void> _submitPostalCode() async {
    final code = _postalController.text.trim();
    if (code.isEmpty || code.length < 4) {
      setState(() {
        _errorMessage = 'please_enter_valid_postal_code'.tr();
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final success = await _locationService.setManualPostalCode(code);
    if (mounted) {
      setState(() => _isSubmitting = false);
      if (success) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          _errorMessage = 'location_not_found'.tr();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF1E293B) : surfaceColor;
    final warmCardSurface =
        isDark ? const Color(0xFF1E222A) : const Color(0xFFF7F2E2);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    final isSignedIn = FirebaseAuth.instance.currentUser != null;
    final hasActiveSaved = _savedAddresses.any(_isSavedAddressActive);
    final isManualOnlyActive =
        _locationService.isManualPostalCode && !hasActiveSaved;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        padding: EdgeInsets.only(
          left: AppSpacing.s20,
          right: AppSpacing.s20,
          top: AppSpacing.s16,
          bottom: AppSpacing.s24 + bottomInset,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 24,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: textSecondary.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: creamColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Iconsax.location5, color: mainColor, size: 22),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'select_location'.tr(),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: textPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${'current_location'.tr()}: ${_locationService.displayLocation}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: textSecondary, size: 22),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),

            Flexible(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Option 1: GPS Location
                    InkWell(
                      onTap: _isSubmitting ? null : _selectGps,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: !_locationService.isManualPostalCode
                              ? shareTint
                              : creamColor.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: !_locationService.isManualPostalCode
                                ? mainColor.withValues(alpha: 0.35)
                                : mainColor.withValues(alpha: 0.08),
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: mainColor,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(Icons.my_location_rounded,
                                  color: creamColor, size: 18),
                            ),
                            const SizedBox(width: AppSpacing.s12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'use_gps_location'.tr(),
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'use_gps_description'.tr(),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!_locationService.isManualPostalCode)
                              Icon(Icons.check_circle_rounded,
                                  color: mainColor, size: 22),
                          ],
                        ),
                      ),
                    ),

                    // Option 2: Saved Addresses from Settings
                    if (isSignedIn) ...[
                      const SizedBox(height: AppSpacing.s16),
                      Row(
                        children: [
                          Icon(Iconsax.bookmark_25, size: 16, color: mainColor),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'saved_addresses'.tr(),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed:
                                _isSubmitting ? null : _openSavedAddressesScreen,
                            icon: Icon(Icons.add_rounded,
                                size: 16, color: mainColor),
                            label: Text(
                              'add_new_address'.tr(),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: mainColor,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s8),
                      if (_isLoadingSavedAddresses)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: mainColor,
                              ),
                            ),
                          ),
                        )
                      else if (_savedAddresses.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: creamColor.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: mainColor.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Text(
                            'no_saved_addresses'.tr(),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        )
                      else
                        ..._savedAddresses.map((item) {
                          final isActive = _isSavedAddressActive(item);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: InkWell(
                              onTap: _isSubmitting
                                  ? null
                                  : () => _selectSavedAddress(item),
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? shareTint
                                      : creamColor.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isActive
                                        ? mainColor.withValues(alpha: 0.35)
                                        : mainColor.withValues(alpha: 0.08),
                                    width: 1.5,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(9),
                                      decoration: BoxDecoration(
                                        color: isActive
                                            ? mainColor
                                            : mainColor.withValues(alpha: 0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        item.isPrimary
                                            ? Icons.home_rounded
                                            : Icons.location_on_rounded,
                                        color:
                                            isActive ? creamColor : mainColor,
                                        size: 17,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.s12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  item.displayTitle,
                                                  style: TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w800,
                                                    color: textPrimary,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              if (item.isPrimary) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: mainColor
                                                        .withValues(alpha: 0.1),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
                                                  ),
                                                  child: Text(
                                                    'primary'.tr(),
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: mainColor,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          if (item
                                              .displaySubtitle.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              item.displaySubtitle,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: textSecondary,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (isActive)
                                      Icon(Icons.check_circle_rounded,
                                          color: mainColor, size: 22),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                    ],

                    const SizedBox(height: AppSpacing.s12),

                    // Option 3: Enter Postal Code Manually
                    InkWell(
                      onTap: () {
                        setState(() {
                          _showManualInput = !_showManualInput;
                        });
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isManualOnlyActive
                              ? shareTint
                              : creamColor.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isManualOnlyActive
                                ? mainColor.withValues(alpha: 0.35)
                                : mainColor.withValues(alpha: 0.08),
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: mainColor,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(Icons.pin_drop_rounded,
                                  color: creamColor, size: 18),
                            ),
                            const SizedBox(width: AppSpacing.s12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'enter_postal_manually'.tr(),
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'enter_postal_description'.tr(),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isManualOnlyActive)
                              Icon(Icons.check_circle_rounded,
                                  color: mainColor, size: 22),
                          ],
                        ),
                      ),
                    ),

                    // Manual Postal Code input box
                    if (_showManualInput) ...[
                      const SizedBox(height: AppSpacing.s16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: warmCardSurface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                              color: mainColor.withValues(alpha: 0.15)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'enter_postal_code_hint'.tr(),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.s8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _postalController,
                                    keyboardType: TextInputType.text,
                                    textInputAction: TextInputAction.done,
                                    onSubmitted: (_) => _submitPostalCode(),
                                    maxLength: 50,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary,
                                      letterSpacing: 1.2,
                                    ),
                                    decoration: InputDecoration(
                                      counterText: '',
                                      hintText: '60385',
                                      prefixIcon: Icon(Iconsax.hashtag,
                                          color: mainColor, size: 18),
                                      filled: true,
                                      fillColor: surfaceColor,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 14, vertical: 12),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                            color: mainColor
                                                .withValues(alpha: 0.2)),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                            color: mainColor
                                                .withValues(alpha: 0.15)),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                            color: mainColor, width: 2),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.s10),
                                ElevatedButton(
                                  onPressed:
                                      _isSubmitting ? null : _submitPostalCode,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: mainColor,
                                    foregroundColor: creamColor,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 20, vertical: 14),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    elevation: 0,
                                  ),
                                  child: _isSubmitting
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white),
                                        )
                                      : Text(
                                          'confirm'.tr(),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14),
                                        ),
                                ),
                              ],
                            ),
                            if (_errorMessage != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFBEFD6),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color: const Color(0xFFF6D99E)),
                                ),
                                child: Row(
                                  children: [
                                    Image.asset(
                                      NImages.emptyComingSoonPng,
                                      width: 52,
                                      height: 42,
                                      fit: BoxFit.contain,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'coming_soon_in_your_area'.tr(),
                                            style: const TextStyle(
                                              color: Color(0xFF173B2F),
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _errorMessage!,
                                            style: const TextStyle(
                                              color: Color(0xFF6B7280),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
