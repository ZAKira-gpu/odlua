// ─────────────────────────────────────────
// Screen: EditDishScreen
// Description: Modern, clean Share Meal edit form mirroring AddDishesScreen:
//              - Follows feedback document (Share update - free version, Item 14)
//              - 1. Photo Section (existing remote images + new local photos)
//              - 2. Dish name (clean white container with #E5E7EB border)
//              - 3. Portions (- / + counter) & Type (Share / Exchange)
//              - 4. Allergens (Contains none vs 14 EU allergens sheet)
//              - 5. Pickup area with LocationSelectionModal
//              - 6. Active / Paused plate status toggle
//              - 7. More details (Description, ingredients, dietary chips, repeat daily)
//              - 8. Save changes CTA & Delete dish button
// ─────────────────────────────────────────

import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iconsax/iconsax.dart';
import 'package:image_picker/image_picker.dart';
import 'package:odlua/layout/home/widgets/header/location_selection_modal.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/models/structured_address_model.dart';

class EditDishScreen extends StatefulWidget {
  final String? dishId;

  const EditDishScreen({super.key, this.dishId});

  @override
  State<EditDishScreen> createState() => _EditDishScreenState();
}

class _EditDishScreenState extends State<EditDishScreen> {
  final _formKey = GlobalKey<FormState>();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DishService _dishService = DishService();
  final ImagePicker _picker = ImagePicker();

  // Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _ingredientsController = TextEditingController();

  // State variables
  bool _isLoading = true;
  bool _isSaving = false;
  int _portions = 1;
  String _shareType = 'free'; // 'free' or 'exchange'
  bool _isAvailable = true;
  bool _isMoreDetailsExpanded = false;
  bool _repeatDaily = false;
  StructuredAddress? _structuredAddress;

  // Images
  List<String> _existingImageUrls = [];
  final List<XFile> _newLocalImages = [];

  // Dietary options
  bool _isHalal = false;
  bool _isVegan = false;
  bool _isVegetarian = false;

  // Allergens
  bool _containsNoAllergens = true;
  bool _hasPeanuts = false;
  bool _hasTreeNuts = false;
  bool _hasDairy = false;
  bool _hasGluten = false;
  bool _hasShellfish = false;
  bool _hasEggs = false;
  bool _hasSoy = false;
  bool _hasFish = false;
  bool _hasSesame = false;
  bool _hasMustard = false;
  bool _hasSulfites = false;
  bool _hasCelery = false;
  bool _hasLupin = false;
  bool _hasMolluscs = false;

  int get _selectedAllergensCount {
    int count = 0;
    if (_hasPeanuts) count++;
    if (_hasTreeNuts) count++;
    if (_hasDairy) count++;
    if (_hasGluten) count++;
    if (_hasShellfish) count++;
    if (_hasEggs) count++;
    if (_hasSoy) count++;
    if (_hasFish) count++;
    if (_hasSesame) count++;
    if (_hasMustard) count++;
    if (_hasSulfites) count++;
    if (_hasCelery) count++;
    if (_hasLupin) count++;
    if (_hasMolluscs) count++;
    return count;
  }

  @override
  void initState() {
    super.initState();
    if (widget.dishId != null) {
      _fetchDishData();
    } else {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _ingredientsController.dispose();
    super.dispose();
  }

  Future<void> _fetchDishData() async {
    if (widget.dishId == null) return;

    try {
      final dish = await _dishService.getDishById(widget.dishId!);
      if (dish != null && mounted) {
        _initializeForm(dish);
      } else {
        if (mounted) {
          _showErrorSnackBar('edit_dish.dish_not_found'.tr());
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      DebugHelper.log('Fetch dish error: $e');
      if (mounted) {
        _showErrorSnackBar('edit_dish.error_loading_dish'.tr());
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _initializeForm(Dish dish) {
    _nameController.text = dish.name;
    _descController.text = dish.description;

    final available = dish.availableStock;
    final total = dish.stock;
    _portions = available > 0 ? available : (total > 0 ? total : 1);

    _shareType = (dish.availabilityType.toLowerCase() == 'exchange' || dish.tags.contains('exchange'))
        ? 'exchange'
        : 'free';

    _isAvailable = dish.isAvailable;
    _repeatDaily = dish.isDaily;

    if (dish.ingredients.isNotEmpty) {
      _ingredientsController.text = dish.ingredients.join(', ');
    }

    _existingImageUrls = List<String>.from(dish.imageUrls);

    // Dietary
    final dietary = dish.dietaryOptions ?? {};
    _isHalal = dietary['halal'] == true || dish.tags.contains('halal');
    _isVegan = dietary['vegan'] == true || dish.tags.contains('vegan');
    _isVegetarian = dietary['vegetarian'] == true || dish.tags.contains('vegetarian');

    // Allergens
    final allergies = dish.allergies ?? {};
    _hasPeanuts = allergies['peanuts'] == true;
    _hasTreeNuts = allergies['tree_nuts'] == true;
    _hasDairy = allergies['dairy'] == true;
    _hasGluten = allergies['gluten'] == true;
    _hasShellfish = allergies['shellfish'] == true;
    _hasEggs = allergies['eggs'] == true;
    _hasSoy = allergies['soy'] == true;
    _hasFish = allergies['fish'] == true;
    _hasSesame = allergies['sesame'] == true;
    _hasMustard = allergies['mustard'] == true;
    _hasSulfites = allergies['sulfites'] == true;
    _hasCelery = allergies['celery'] == true;
    _hasLupin = allergies['lupin'] == true;
    _hasMolluscs = allergies['molluscs'] == true;
    _containsNoAllergens = _selectedAllergensCount == 0;

    // Address
    if (dish.exactLocation != null) {
      _structuredAddress = dish.exactLocation;
    }
  }

  void _clearAllergens() {
    setState(() {
      _hasPeanuts = false;
      _hasTreeNuts = false;
      _hasDairy = false;
      _hasGluten = false;
      _hasShellfish = false;
      _hasEggs = false;
      _hasSoy = false;
      _hasFish = false;
      _hasSesame = false;
      _hasMustard = false;
      _hasSulfites = false;
      _hasCelery = false;
      _hasLupin = false;
      _hasMolluscs = false;
      _containsNoAllergens = true;
    });
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  List<String> _buildTags() {
    final tags = <String>['share'];
    if (_shareType == 'exchange') tags.add('exchange');
    if (_isHalal) tags.add('halal');
    if (_isVegan) tags.add('vegan');
    if (_isVegetarian) tags.add('vegetarian');
    return tags;
  }

  Future<void> _pickImages() async {
    try {
      final List<XFile> images = await _picker.pickMultiImage(
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 85,
      );

      if (images.isEmpty) return;

      final totalImages = _existingImageUrls.length + _newLocalImages.length + images.length;
      if (totalImages > 5) {
        _showErrorSnackBar('max_images_allowed'.tr());
        return;
      }

      if (mounted) {
        setState(() {
          _newLocalImages.addAll(images);
        });
      }
    } on PlatformException catch (e) {
      _showErrorSnackBar('${'failed_pick_images'.tr()} ${e.message}');
    } catch (_) {
      _showErrorSnackBar('failed_pick_images_generic'.tr());
    }
  }

  void _removeExistingImage(int index) {
    setState(() => _existingImageUrls.removeAt(index));
  }

  void _removeNewImage(int index) {
    setState(() => _newLocalImages.removeAt(index));
  }

  Future<List<String>> _uploadImages(List<XFile> images) async {
    List<String> imageUrls = [];
    for (var image in images) {
      try {
        final file = File(image.path);
        if (await file.exists()) {
          final ref = FirebaseStorage.instance
              .ref()
              .child('dishes')
              .child('${DateTime.now().millisecondsSinceEpoch}_${image.name}');
          await ref.putFile(file);
          final url = await ref.getDownloadURL();
          imageUrls.add(url);
        }
      } catch (e) {
        DebugHelper.log('Error uploading image ${image.name}: $e');
      }
    }
    return imageUrls;
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;

    final user = _auth.currentUser;
    if (user == null) {
      _showErrorSnackBar('edit_dish.user_not_authenticated'.tr());
      return;
    }

    if (widget.dishId == null) return;

    setState(() => _isSaving = true);

    try {
      // 1. Upload new images if any
      List<String> newlyUploadedUrls = [];
      if (_newLocalImages.isNotEmpty) {
        newlyUploadedUrls = await _uploadImages(_newLocalImages);
      }

      final allImageUrls = [..._existingImageUrls, ...newlyUploadedUrls];

      // 2. Location data (re-geocode to the most precise point)
      Map<String, dynamic> locationData = {};
      Map<String, dynamic> geoData = {};
      if (_structuredAddress != null) {
        final precise = await LocationService().geocodeFullAddress(
          street: _structuredAddress!.streetName,
          houseNumber: _structuredAddress!.buildingNumber,
          postalCode: _structuredAddress!.postalCode,
          city: _structuredAddress!.city,
          countryCode: _structuredAddress!.countryCode?.isNotEmpty == true
              ? _structuredAddress!.countryCode
              : _structuredAddress!.country,
        );
        if (precise != null &&
            (precise.precision == 'street' ||
                !LocationService.isValidCoordinates(
                  _structuredAddress!.coordinates.latitude,
                  _structuredAddress!.coordinates.longitude,
                ))) {
          _structuredAddress = _structuredAddress!.copyWith(
            coordinates: GeoPoint(precise.lat, precise.lng),
          );
        }
        final gLat = _structuredAddress!.coordinates.latitude;
        final gLng = _structuredAddress!.coordinates.longitude;
        if (LocationService.isValidCoordinates(gLat, gLng)) {
          geoData = {
            'lat': gLat,
            'lng': gLng,
            'geo': GeoPoint(gLat, gLng),
            'geoPrecision':
                precise?.precision == 'street' ? 'street' : 'area',
          };
        }
        locationData = {
          'city': _structuredAddress!.city,
          'postalCode': _structuredAddress!.postalCode,
          'country': _structuredAddress!.country,
          'countryCode': _structuredAddress!.countryCode,
          'formattedAddress': _structuredAddress!.formattedAddress,
          'latitude': _structuredAddress!.coordinates.latitude,
          'longitude': _structuredAddress!.coordinates.longitude,
        };
      }

      final dietaryOptions = {
        'halal': _isHalal,
        'vegan': _isVegan,
        'vegetarian': _isVegetarian,
      };

      final allergiesMap = {
        'peanuts': _hasPeanuts,
        'tree_nuts': _hasTreeNuts,
        'dairy': _hasDairy,
        'gluten': _hasGluten,
        'shellfish': _hasShellfish,
        'eggs': _hasEggs,
        'soy': _hasSoy,
        'fish': _hasFish,
        'sesame': _hasSesame,
        'mustard': _hasMustard,
        'sulfites': _hasSulfites,
        'celery': _hasCelery,
        'lupin': _hasLupin,
        'molluscs': _hasMolluscs,
      };

      final dishData = <String, dynamic>{
        'name': _nameController.text.trim(),
        'description': _descController.text.trim(),
        'price': 0.0,
        'stock': _portions,
        'availableStock': _portions,
        'quantityAvailable': _portions,
        'isAvailable': _isAvailable && _portions > 0,
        'category': 'share',
        'isSharing': true,
        'availabilityType': _shareType == 'exchange' ? 'exchange' : 'donate',
        'currency': 'EUR',
        'tags': _buildTags(),
        'ingredients': _ingredientsController.text.isNotEmpty
            ? _ingredientsController.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : [],
        'dietaryOptions': dietaryOptions,
        'dietaryTags': _buildTags(),
        'allergies': allergiesMap,
        'imageURLs': allImageUrls,
        if (_structuredAddress != null)
          'exactLocation': _structuredAddress!.toFirestore(),
        if (_structuredAddress != null &&
            _structuredAddress!.country.isNotEmpty)
          'country': _structuredAddress!.country,
        if (_structuredAddress != null)
          'countryCode': LocationService.normalizeCountryCode(
            _structuredAddress!.countryCode?.isNotEmpty == true
                ? _structuredAddress!.countryCode
                : _structuredAddress!.country,
          ),
        if (locationData.isNotEmpty) 'location': locationData,
        ...geoData,
        'updatedAt': FieldValue.serverTimestamp(),
        'isDaily': _repeatDaily,
        // Item 14 & Item 6: when activating/saving, reset 72h window & expiration so old plate becomes active!
        if (_isAvailable && _portions > 0) ...{
          'createdAt': FieldValue.serverTimestamp(),
          'reservedCount': 0,
          'expirationDate':
              Timestamp.fromDate(DateTime.now().add(const Duration(days: 3))),
        },
      };

      await _firestore.collection('dishes').doc(widget.dishId!).update(dishData);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('edit_dish.dish_updated_successfully'.tr()),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      DebugHelper.log('Error updating dish: $e');
      if (mounted) {
        _showErrorSnackBar('edit_dish.failed_to_save_dish'.tr());
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _confirmDelete() {
    if (widget.dishId == null) return;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFECACA), width: 2),
                ),
                child: const Icon(Iconsax.trash, color: Color(0xFFEF4444), size: 30),
              ),
              const SizedBox(height: 16),
              Text(
                'edit_dish.confirm_delete_title'.tr(),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                'edit_dish.confirm_delete_message'.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.grey.shade700,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        side: BorderSide(color: Colors.grey.shade300),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: Text('edit_dish.cancel_action'.tr()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        try {
                          await _firestore.collection('dishes').doc(widget.dishId!).delete();
                          if (mounted) Navigator.pop(context);
                        } catch (e) {
                          DebugHelper.log('Delete error: $e');
                          if (mounted) {
                            _showErrorSnackBar('edit_dish.failed_delete_dish'.tr());
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFEF4444),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        elevation: 0,
                      ),
                      child: Text('edit_dish.delete_action'.tr()),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAllergensBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.75,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'allergens_declared'.tr(),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Select any common EU allergens present in this dish to keep neighbors safe.'.tr(),
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                    ),
                    const Divider(height: 24),
                    Expanded(
                      child: ListView(
                        children: [
                          _buildModalAllergyTile('Peanuts / فستق سوداني', _hasPeanuts, (v) {
                            setModalState(() => _hasPeanuts = v);
                            setState(() => _hasPeanuts = v);
                          }),
                          _buildModalAllergyTile('Tree Nuts / مكسرات', _hasTreeNuts, (v) {
                            setModalState(() => _hasTreeNuts = v);
                            setState(() => _hasTreeNuts = v);
                          }),
                          _buildModalAllergyTile('Dairy / حليب ومشتقاته', _hasDairy, (v) {
                            setModalState(() => _hasDairy = v);
                            setState(() => _hasDairy = v);
                          }),
                          _buildModalAllergyTile('Gluten / جلوتين', _hasGluten, (v) {
                            setModalState(() => _hasGluten = v);
                            setState(() => _hasGluten = v);
                          }),
                          _buildModalAllergyTile('Shellfish / قشريات', _hasShellfish, (v) {
                            setModalState(() => _hasShellfish = v);
                            setState(() => _hasShellfish = v);
                          }),
                          _buildModalAllergyTile('Eggs / بيض', _hasEggs, (v) {
                            setModalState(() => _hasEggs = v);
                            setState(() => _hasEggs = v);
                          }),
                          _buildModalAllergyTile('Soy / صويا', _hasSoy, (v) {
                            setModalState(() => _hasSoy = v);
                            setState(() => _hasSoy = v);
                          }),
                          _buildModalAllergyTile('Fish / سمك', _hasFish, (v) {
                            setModalState(() => _hasFish = v);
                            setState(() => _hasFish = v);
                          }),
                          _buildModalAllergyTile('Sesame / سمسم', _hasSesame, (v) {
                            setModalState(() => _hasSesame = v);
                            setState(() => _hasSesame = v);
                          }),
                          _buildModalAllergyTile('Mustard / خردل', _hasMustard, (v) {
                            setModalState(() => _hasMustard = v);
                            setState(() => _hasMustard = v);
                          }),
                          _buildModalAllergyTile('Sulfites / كبريتيت', _hasSulfites, (v) {
                            setModalState(() => _hasSulfites = v);
                            setState(() => _hasSulfites = v);
                          }),
                          _buildModalAllergyTile('Celery / كرفس', _hasCelery, (v) {
                            setModalState(() => _hasCelery = v);
                            setState(() => _hasCelery = v);
                          }),
                          _buildModalAllergyTile('Lupin / ترمس', _hasLupin, (v) {
                            setModalState(() => _hasLupin = v);
                            setState(() => _hasLupin = v);
                          }),
                          _buildModalAllergyTile('Molluscs / رخويات', _hasMolluscs, (v) {
                            setModalState(() => _hasMolluscs = v);
                            setState(() => _hasMolluscs = v);
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF173B2F),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(
                          'done'.tr(),
                          style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildModalAllergyTile(String title, bool value, ValueChanged<bool> onChanged) {
    return CheckboxListTile(
      value: value,
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      activeColor: const Color(0xFF173B2F),
      dense: true,
      contentPadding: EdgeInsets.zero,
      onChanged: (v) => onChanged(v ?? false),
    );
  }

  Widget _buildSharePhotoPicker() {
    final totalCount = _existingImageUrls.length + _newLocalImages.length;

    if (totalCount == 0) {
      return GestureDetector(
        onTap: _pickImages,
        child: Container(
          width: double.infinity,
          height: 104,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF173B2F).withValues(alpha: 0.18),
              width: 1.2,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F2E2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF173B2F).withValues(alpha: 0.15)),
                ),
                child: const Icon(Icons.camera_alt_outlined, color: Color(0xFF173B2F), size: 22),
              ),
              const SizedBox(width: 14),
              Text(
                'add_photo'.tr(),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF173B2F),
                ),
              ),
              const Spacer(),
              // Decorative warm steam & bowl sketch (PDF Page 8 #2)
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(width: 2, height: 7, color: const Color(0xFFD97706).withValues(alpha: 0.6)),
                      const SizedBox(width: 3),
                      Container(width: 2, height: 10, color: const Color(0xFFD97706).withValues(alpha: 0.8)),
                      const SizedBox(width: 3),
                      Container(width: 2, height: 7, color: const Color(0xFFD97706).withValues(alpha: 0.6)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Icon(Icons.soup_kitchen_outlined, size: 24, color: const Color(0xFF173B2F).withValues(alpha: 0.35)),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          // Existing remote images
          ..._existingImageUrls.asMap().entries.map((entry) {
            final idx = entry.key;
            final url = entry.value;
            return Container(
              width: 96,
              height: 96,
              margin: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: CachedNetworkImage(memCacheWidth: 600, 
                      imageUrl: url,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: const Color(0xFFF7F2E2)),
                      errorWidget: (_, __, ___) => const Icon(Icons.broken_image),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () => _removeExistingImage(idx),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close, color: Colors.white, size: 14),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),

          // Newly selected local images
          ..._newLocalImages.asMap().entries.map((entry) {
            final idx = entry.key;
            final file = entry.value;
            return Container(
              width: 96,
              height: 96,
              margin: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: kIsWeb
                        ? Image.network(file.path, fit: BoxFit.cover)
                        : Image.file(File(file.path), fit: BoxFit.cover),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () => _removeNewImage(idx),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close, color: Colors.white, size: 14),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),

          // Add photo button if < 5
          if (totalCount < 5)
            GestureDetector(
              onTap: _pickImages,
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF173B2F).withValues(alpha: 0.3), width: 1.2),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.add_a_photo_outlined, color: Color(0xFF173B2F), size: 24),
                    const SizedBox(height: 4),
                    Text(
                      '$totalCount/5',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF173B2F)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFFFBF8F0),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF173B2F)),
        ),
      );
    }

    final structuredParts = _structuredAddress != null
        ? [
            if (_structuredAddress!.postalCode?.trim().isNotEmpty == true)
              _structuredAddress!.postalCode!.trim(),
            if (_structuredAddress!.city.trim().isNotEmpty)
              _structuredAddress!.city.trim(),
          ]
        : <String>[];
    final locationDisplay = structuredParts.isNotEmpty
        ? structuredParts.join(' ')
        : (LocationService().displayLocation.isNotEmpty
            ? LocationService().displayLocation
            : '60385 Frankfurt');

    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F0),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: Color(0xFF173B2F)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'edit_dish_title'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: Color(0xFF173B2F),
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFFFBF8F0),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Iconsax.trash, color: Color(0xFFEF4444), size: 22),
            onPressed: _confirmDelete,
            tooltip: 'edit_dish.delete_action'.tr(),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          physics: const BouncingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Photo Section (Page 8 #2)
              _buildSharePhotoPicker(),
              const SizedBox(height: 18),

              // 2. Dish Name (Page 8 #3)
              const Text(
                'Dish name',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF173B2F),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.centerLeft,
                child: TextFormField(
                  controller: _nameController,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF173B2F),
                  ),
                  decoration: const InputDecoration(
                    hintText: 'e.g. Red lentil soup',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintStyle: TextStyle(fontSize: 14, color: Color(0xFF9CA3AF), fontWeight: FontWeight.w400),
                  ),
                  validator: (val) => val == null || val.trim().isEmpty ? 'please_enter_dish_name'.tr() : null,
                ),
              ),
              const SizedBox(height: 18),

              // 3. Portions & Type in one Row (Page 8 #4)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Portions column
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Portions',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF173B2F),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                onPressed: _portions > 1 ? () => setState(() => _portions--) : null,
                                icon: const Icon(Icons.remove, size: 20, color: Color(0xFF173B2F)),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              ),
                              Text(
                                '$_portions',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF173B2F),
                                ),
                              ),
                              IconButton(
                                onPressed: _portions < 20 ? () => setState(() => _portions++) : null,
                                icon: const Icon(Icons.add, size: 20, color: Color(0xFF173B2F)),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  // Type column (Share vs Exchange)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Type',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF173B2F),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF7F2E2),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          padding: const EdgeInsets.all(4),
                          child: Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _shareType = 'free'),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: _shareType == 'free' ? const Color(0xFF173B2F) : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      'Share',
                                      style: TextStyle(
                                        color: _shareType == 'free' ? Colors.white : const Color(0xFF173B2F),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _shareType = 'exchange'),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: _shareType == 'exchange' ? const Color(0xFF173B2F) : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      'Exchange',
                                      style: TextStyle(
                                        color: _shareType == 'exchange' ? Colors.white : const Color(0xFF173B2F),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 4. Allergens (Page 8 #5)
              const Text(
                'Allergens',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF173B2F),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        _clearAllergens();
                        setState(() => _containsNoAllergens = true);
                      },
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: _containsNoAllergens ? const Color(0xFF173B2F) : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _containsNoAllergens ? const Color(0xFF173B2F) : Colors.grey.shade300,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Contains none',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _containsNoAllergens ? Colors.white : const Color(0xFF173B2F),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _containsNoAllergens = false);
                        _showAllergensBottomSheet();
                      },
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: !_containsNoAllergens && _selectedAllergensCount > 0
                              ? const Color(0xFF173B2F)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: !_containsNoAllergens && _selectedAllergensCount > 0
                                ? const Color(0xFF173B2F)
                                : Colors.grey.shade300,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          !_containsNoAllergens && _selectedAllergensCount > 0
                              ? 'Allergens ($_selectedAllergensCount)'
                              : 'Select allergens',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: !_containsNoAllergens && _selectedAllergensCount > 0
                                ? Colors.white
                                : const Color(0xFF173B2F),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 5. Pickup Area (Page 8 #6)
              const Text(
                'Pickup area',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF173B2F),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F2E2),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF173B2F).withValues(alpha: 0.12)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            locationDisplay,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF173B2F),
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Your address is never shown',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF56685F),
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final changed = await LocationSelectionModal.show(context);
                        if (changed == true && mounted) {
                          final loc = LocationService();
                          final pos = loc.currentPosition;
                          final lat = (pos?['latitude'] as num?)?.toDouble();
                          final lng = (pos?['longitude'] as num?)?.toDouble();
                          if (lat != null &&
                              lng != null &&
                              (lat != 0.0 || lng != 0.0)) {
                            final sameCity = _structuredAddress != null &&
                                _structuredAddress!.city.trim().toLowerCase() ==
                                    loc.city.trim().toLowerCase();
                            setState(() {
                              _structuredAddress = StructuredAddress(
                                city: loc.city.isNotEmpty
                                    ? loc.city
                                    : (_structuredAddress?.city ?? ''),
                                country: loc.countryName.isNotEmpty
                                    ? loc.countryName
                                    : (_structuredAddress?.country ?? ''),
                                countryCode: loc.countryCode.isNotEmpty
                                    ? loc.countryCode
                                    : _structuredAddress?.countryCode,
                                streetName: sameCity
                                    ? (_structuredAddress?.streetName ?? '')
                                    : '',
                                postalCode: loc.postalCode.trim().isNotEmpty
                                    ? loc.postalCode.trim()
                                    : null,
                                coordinates: GeoPoint(lat, lng),
                                formattedAddress: loc.displayLocation,
                                createdAt: DateTime.now(),
                              );
                            });
                          } else {
                            setState(() {});
                          }
                        }
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF173B2F),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text(
                        'Change',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF173B2F),
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 6. Plate Status Card (Item 14 & 22)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: _isAvailable ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isAvailable ? 'plate_is_active'.tr() : 'plate_is_paused'.tr(),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF173B2F),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _isAvailable
                                ? 'visible_to_neighbours'.tr()
                                : 'hidden_from_explore'.tr(),
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _isAvailable,
                      activeThumbColor: const Color(0xFF173B2F),
                      onChanged: (val) => setState(() => _isAvailable = val),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 7. More Details (Optional) (Page 8 #7)
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    title: const Text(
                      'More details optional',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF173B2F),
                      ),
                    ),
                    initiallyExpanded: _isMoreDetailsExpanded,
                    onExpansionChanged: (val) => setState(() => _isMoreDetailsExpanded = val),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Description',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF173B2F)),
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _descController,
                              maxLength: 300,
                              maxLines: 2,
                              decoration: InputDecoration(
                                hintText: 'dish_description_hint'.tr(),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: Colors.grey.shade300),
                                ),
                                hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Ingredients',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF173B2F)),
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _ingredientsController,
                              decoration: InputDecoration(
                                hintText: 'e.g. Lentils, lemon, cumin, onions',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: Colors.grey.shade300),
                                ),
                                hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              children: [
                                FilterChip(
                                  label: Text('halal'.tr()),
                                  selected: _isHalal,
                                  onSelected: (val) => setState(() => _isHalal = val),
                                  selectedColor: const Color(0xFFEAF3DE),
                                  checkmarkColor: const Color(0xFF276A3C),
                                ),
                                FilterChip(
                                  label: Text('vegan'.tr()),
                                  selected: _isVegan,
                                  onSelected: (val) => setState(() => _isVegan = val),
                                  selectedColor: const Color(0xFFEAF3DE),
                                  checkmarkColor: const Color(0xFF276A3C),
                                ),
                                FilterChip(
                                  label: Text('vegetarian'.tr()),
                                  selected: _isVegetarian,
                                  onSelected: (val) => setState(() => _isVegetarian = val),
                                  selectedColor: const Color(0xFFEAF3DE),
                                  checkmarkColor: const Color(0xFF276A3C),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('share_daily_repeat'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                              subtitle: Text('share_daily_repeat_desc'.tr(), style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
                              value: _repeatDaily,
                              activeThumbColor: const Color(0xFF173B2F),
                              onChanged: (val) => setState(() => _repeatDaily = val),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // 8. Save Changes CTA Button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveChanges,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF173B2F),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 1,
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Iconsax.tick_circle, color: Colors.white, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              'save_changes'.tr(),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 12),

              // Delete button (secondary)
              Center(
                child: TextButton.icon(
                  onPressed: _confirmDelete,
                  icon: const Icon(Iconsax.trash, size: 16, color: Color(0xFFEF4444)),
                  label: Text(
                    'edit_dish.delete_action'.tr(),
                    style: const TextStyle(
                      color: Color(0xFFEF4444),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
