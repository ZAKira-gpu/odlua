// ─────────────────────────────────────────
// Screen: AddDishesScreen ("Add Food")
// Description: Streamlined food listing screen for sellers & home chefs.
//              Preloads seller profile info (address, schedule, cuisine)
//              with zero redundant data entry.
// Contains: Image picker, food type chips, cuisine selection, price & unit,
//           spice level, allergen modal sheet, profile address preload,
//           publish to Firestore & Storage.
// ─────────────────────────────────────────

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:odlua/app.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/layout/home/widgets/header/location_selection_modal.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/models/structured_address_model.dart';
import 'package:odlua/utils/location/widgets/location_selector_widget.dart';
import '../../../utils/theme/custom_themes/main_colors.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/layout/stories/create_story_screen.dart';
import 'package:odlua/layout/taste/taste_models.dart';

class AddDishesScreen extends StatefulWidget {
  /// When set, the Share form starts filled with this menu dish
  /// (photos, name, description, allergens, diet).
  final TasteDish? fromMenu;

  const AddDishesScreen({super.key, this.fromMenu});

  @override
  State<AddDishesScreen> createState() => _AddDishesScreenState();
}

class _AddDishesScreenState extends State<AddDishesScreen> {
  final _formKey = GlobalKey<FormState>();
  final List<XFile> _selectedImages = [];
  final List<String> _prefilledImageUrls = [];
  final ImagePicker _picker = ImagePicker();

  // Text Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _quantityController = TextEditingController();
  final TextEditingController _tagsController = TextEditingController();
  final TextEditingController _prepTimeController = TextEditingController();
  final TextEditingController _ingredientsController = TextEditingController();
  final TextEditingController _expirationController = TextEditingController();
  final TextEditingController _dailyQuantityController = TextEditingController();

  // 7 Cultural Regions (as text, no flags per Task 19)
  String _selectedCuisine = 'region_north_africa';
  final List<String> _culturalRegions = [
    'region_north_africa',
    'region_middle_east',
    'region_mediterranean',
    'region_asia',
    'region_africa',
    'region_latin_america',
    'region_europe',
  ];

  // Taste Menu Sections (Task 29)
  String _selectedCategory = 'starters';
  final List<Map<String, String>> _restaurantSections = [
    {'key': 'starters', 'label': 'menu_sec_starters', 'icon': '🥗'},
    {'key': 'mains', 'label': 'menu_sec_mains', 'icon': '🍲'},
    {'key': 'desserts', 'label': 'menu_sec_desserts', 'icon': '🍰'},
    {'key': 'soft_drinks', 'label': 'menu_sec_soft_drinks', 'icon': '🥤'},
  ];

  final List<Map<String, String>> _bakerySections = [
    {'key': 'bread', 'label': 'menu_sec_bread', 'icon': '🥖'},
    {'key': 'pastries', 'label': 'menu_sec_pastries', 'icon': '🥐'},
    {'key': 'cakes_sweets', 'label': 'menu_sec_cakes_sweets', 'icon': '🎂'},
    {'key': 'savoury', 'label': 'menu_sec_savoury', 'icon': '🥟'},
  ];

  // Discover Product Types (6 types per Task 20 & 30, strictly no alcohol)
  final List<Map<String, String>> _discoverCategories = [
    {'key': 'fruit_veg', 'label': 'discover_fruit_veg', 'icon': '🍎'},
    {'key': 'pantry', 'label': 'discover_pantry', 'icon': '🌾'},
    {'key': 'honey_spreads', 'label': 'discover_honey_spreads', 'icon': '🍯'},
    {'key': 'spices_oils', 'label': 'discover_spices_oils', 'icon': '🫒'},
    {'key': 'soft_drinks', 'label': 'discover_soft_drinks', 'icon': '🧃'},
    {'key': 'other', 'label': 'discover_other', 'icon': '📦'},
  ];

  // Price & Sold As Unit (Task 30)
  bool _isSharing = false;
  String _selectedSoldAs = 'portion';
  final List<Map<String, String>> _soldAsUnits = [
    {'key': 'portion', 'label': 'per_portion'},
    {'key': 'piece', 'label': 'per_piece'},
    {'key': 'box', 'label': 'per_box'},
    {'key': 'kg', 'label': 'per_kg'},
    {'key': 'jar', 'label': 'per_jar'},
  ];

  // Spice Level (PDF Page 9)
  String _selectedSpiceLevel = 'none'; // 'none', 'mild', 'spicy'

  // Daily refresh mode
  bool _isDaily = false;

  // Dietary options
  bool _isHalal = false;
  bool _isVegan = false;
  bool _isVegetarian = false;

  // 14 EU Allergens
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

  bool _deliveryAvailable = true;
  bool _pickupAvailable = true;

  final List<String> _tags = [];
  final List<String> _ingredients = [];

  // Seller & Address Preload (Zero repeated input per PDF!)
  StructuredAddress? _structuredAddress;
  bool _hasProfileAddress = false;
  bool _showManualLocationPicker = false;
  String _sellerBusinessType = 'home_chef';
  String? _sellerBusinessName;
  String? _sellerOperatingSchedule;

  bool _showAddressTitle = false;
  bool _isAdvancedExpanded = false;
  bool _isUploading = false;
  bool _isSeller = false;
  String _selectedMode = 'share'; // 'share', 'taste', 'discover'
  String _shareType = 'free'; // 'free' (Share for free) or 'exchange' (Exchange)
  int _sharePortions = 2; // 1 to 5
  String _cookedDate = 'today'; // 'today' or 'yesterday'
  bool _containsNoAllergens = false;
  bool _isMoreDetailsExpanded = false;
  bool _repeatDaily = false;

  @override
  void initState() {
    super.initState();
    _quantityController.text = '5';
    _priceController.text = '8.50';
    final menuDish = widget.fromMenu;
    if (menuDish != null) _applyMenuDish(menuDish);
    _loadSellerProfileAndAddress();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkShareRulesOnEntry();
    });
  }

  void _applyMenuDish(TasteDish d) {
    _selectedMode = 'share';
    _nameController.text = d.name;
    _descController.text = d.description;
    _prefilledImageUrls.addAll(d.images.where((u) => u.startsWith('http')).take(5));
    final a = d.allergens.toSet();
    _hasPeanuts = a.contains('peanuts');
    _hasTreeNuts = a.contains('tree_nuts');
    _hasDairy = a.contains('dairy');
    _hasGluten = a.contains('gluten');
    _hasShellfish = a.contains('shellfish');
    _hasEggs = a.contains('eggs');
    _hasSoy = a.contains('soy');
    _hasFish = a.contains('fish');
    _hasSesame = a.contains('sesame');
    _hasMustard = a.contains('mustard');
    _hasSulfites = a.contains('sulfites');
    _hasCelery = a.contains('celery');
    _hasLupin = a.contains('lupin');
    _hasMolluscs = a.contains('molluscs');
    _containsNoAllergens = a.isEmpty;
    _isHalal = d.diet['halal'] == true;
    _isVegan = d.diet['vegan'] == true;
    _isVegetarian = d.diet['vegetarian'] == true;
  }

  Future<void> _checkShareRulesOnEntry() async {
    if (!mounted) return;
    if (_isSeller && _selectedMode != 'share') return;
    final accepted = await LegalLinksHelper.ensureShareRulesAccepted(context);
    if (!accepted && mounted) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        OdluaCubit.get(context).changeBottomNavBar(0);
      }
    }
  }

  Future<void> _loadSellerProfileAndAddress() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data()!;
        _sellerBusinessType = data['businessType'] as String? ?? 'home_chef';
        _sellerBusinessName = data['businessName'] as String?;
        _sellerOperatingSchedule = data['operatingSchedule'] as String?;
        _isSeller = data['businessApproved'] == true;
        if (!_isSeller) {
          _selectedMode = 'share';
        }

        // Preload cuisine / region from profile
        if (data['cuisine'] != null && (data['cuisine'] as String).isNotEmpty) {
          final profileCuisine = data['cuisine'] as String;
          if (_culturalRegions.contains(profileCuisine)) {
            _selectedCuisine = profileCuisine;
          }
        }

        // Preload pickup address
        if (data['pickupAddress'] != null && data['pickupAddress'] is Map) {
          _structuredAddress = StructuredAddress.fromFirestore(
              Map<String, dynamic>.from(data['pickupAddress'] as Map));
          _hasProfileAddress = true;
        } else if (data['exactLocation'] != null &&
            data['exactLocation'] is Map) {
          _structuredAddress = StructuredAddress.fromFirestore(
              Map<String, dynamic>.from(data['exactLocation'] as Map));
          _hasProfileAddress = true;
        }

        _showAddressTitle = data['showAddressTitle'] == true;
      }

      // If no address in userDoc, check saved_addresses subcollection
      if (_structuredAddress == null) {
        final addressesSnapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('saved_addresses')
            .where('isPrimary', isEqualTo: true)
            .limit(1)
            .get();

        if (addressesSnapshot.docs.isNotEmpty) {
          _structuredAddress =
              StructuredAddress.fromFirestore(addressesSnapshot.docs.first.data());
          _hasProfileAddress = true;
        }
      }

      // Repair missing/zero coordinates on loaded profile/saved address if needed
      if (_structuredAddress != null &&
          !LocationService.isValidCoordinates(
            _structuredAddress!.coordinates.latitude,
            _structuredAddress!.coordinates.longitude,
          )) {
        final query = [
          if (_structuredAddress!.postalCode?.trim().isNotEmpty == true)
            _structuredAddress!.postalCode!.trim(),
          if (_structuredAddress!.city.trim().isNotEmpty)
            _structuredAddress!.city.trim(),
        ].join(' ');
        if (query.isNotEmpty) {
          final resolved = await LocationService().resolveQueryCoordinates(
            query,
            countryCode: _structuredAddress!.countryCode?.isNotEmpty == true
                ? _structuredAddress!.countryCode
                : _structuredAddress!.country,
          );
          if (resolved != null) {
            _structuredAddress = _structuredAddress!.copyWith(
              coordinates: GeoPoint(resolved.lat, resolved.lng),
            );
          }
        }
      }

      // If still no address, show the picker directly
      if (_structuredAddress == null) {
        _showManualLocationPicker = true;
      }

      if (mounted) setState(() {});
    } catch (e) {
      DebugHelper.log('Error loading seller address: $e');
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _priceController.dispose();
    _quantityController.dispose();
    _tagsController.dispose();
    _prepTimeController.dispose();
    _ingredientsController.dispose();
    _expirationController.dispose();
    _dailyQuantityController.dispose();
    super.dispose();
  }

  // ── Allergen Selector Bottom Sheet ──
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
                      'Select any common EU allergens present in this dish to keep customers safe.',
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                    ),
                    const Divider(height: 24),
                    Expanded(
                      child: ListView(
                        children: [
                          _buildModalAllergyTile('Peanuts / فستق سوداني', _hasPeanuts,
                              (v) {
                            setModalState(() => _hasPeanuts = v);
                            setState(() => _hasPeanuts = v);
                          }),
                          _buildModalAllergyTile('Tree Nuts / مكسرات', _hasTreeNuts,
                              (v) {
                            setModalState(() => _hasTreeNuts = v);
                            setState(() => _hasTreeNuts = v);
                          }),
                          _buildModalAllergyTile('Dairy / حليب ومشتقاته', _hasDairy,
                              (v) {
                            setModalState(() => _hasDairy = v);
                            setState(() => _hasDairy = v);
                          }),
                          _buildModalAllergyTile('Gluten / جلوتين', _hasGluten, (v) {
                            setModalState(() => _hasGluten = v);
                            setState(() => _hasGluten = v);
                          }),
                          _buildModalAllergyTile('Eggs / بيض', _hasEggs, (v) {
                            setModalState(() => _hasEggs = v);
                            setState(() => _hasEggs = v);
                          }),
                          _buildModalAllergyTile('Fish / أسماك', _hasFish, (v) {
                            setModalState(() => _hasFish = v);
                            setState(() => _hasFish = v);
                          }),
                          _buildModalAllergyTile('Shellfish / قشريات', _hasShellfish,
                              (v) {
                            setModalState(() => _hasShellfish = v);
                            setState(() => _hasShellfish = v);
                          }),
                          _buildModalAllergyTile('Soy / صويا', _hasSoy, (v) {
                            setModalState(() => _hasSoy = v);
                            setState(() => _hasSoy = v);
                          }),
                          _buildModalAllergyTile('Sesame / سمسم', _hasSesame, (v) {
                            setModalState(() => _hasSesame = v);
                            setState(() => _hasSesame = v);
                          }),
                          _buildModalAllergyTile('Mustard / خردل', _hasMustard, (v) {
                            setModalState(() => _hasMustard = v);
                            setState(() => _hasMustard = v);
                          }),
                          _buildModalAllergyTile('Celery / كرفس', _hasCelery, (v) {
                            setModalState(() => _hasCelery = v);
                            setState(() => _hasCelery = v);
                          }),
                          _buildModalAllergyTile('Sulfites / كبريتات', _hasSulfites,
                              (v) {
                            setModalState(() => _hasSulfites = v);
                            setState(() => _hasSulfites = v);
                          }),
                          _buildModalAllergyTile('Lupin / ترمس', _hasLupin, (v) {
                            setModalState(() => _hasLupin = v);
                            setState(() => _hasLupin = v);
                          }),
                          _buildModalAllergyTile('Molluscs / رخويات', _hasMolluscs,
                              (v) {
                            setModalState(() => _hasMolluscs = v);
                            setState(() => _hasMolluscs = v);
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: mainColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          'done_selected'.tr(args: ['$_selectedAllergensCount']),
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

  Widget _buildModalAllergyTile(
      String title, bool isSelected, Function(bool) onChanged) {
    return CheckboxListTile(
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
      value: isSelected,
      activeColor: mainColor,
      dense: true,
      controlAffinity: ListTileControlAffinity.trailing,
      onChanged: (val) => onChanged(val ?? false),
    );
  }

  // ── Image Picker ──
  Future<void> _pickImages() async {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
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
              Text(
                'add_photos'.tr(),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: mainColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.camera_alt_rounded,
                      color: mainColor),
                ),
                title: Text('camera'.tr()),
                onTap: () async {
                  Navigator.pop(ctx);
                  try {
                    final XFile? photo = await _picker.pickImage(
                      source: ImageSource.camera,
                      maxWidth: 1000,
                      maxHeight: 1000,
                      imageQuality: 85,
                    );
                    if (photo != null) {
                      if (_selectedImages.length >= 5) {
                        _showErrorSnackBar('max_images_error'.tr());
                        return;
                      }
                      setState(() => _selectedImages.add(photo));
                    }
                  } catch (e) {
                    _showErrorSnackBar('failed_pick_images_generic'.tr());
                  }
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.purple.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.photo_library_rounded,
                      color: Colors.purple),
                ),
                title: Text('gallery'.tr()),
                onTap: () async {
                  Navigator.pop(ctx);
                  try {
                    final List<XFile> images = await _picker.pickMultiImage(
                      maxWidth: 1000,
                      maxHeight: 1000,
                      imageQuality: 85,
                    );
                    if (images.isEmpty) return;
                    if (images.length + _selectedImages.length > 5) {
                      _showErrorSnackBar('max_images_error'.tr());
                      return;
                    }
                    setState(() => _selectedImages.addAll(images));
                  } catch (e) {
                    try {
                      final XFile? single = await _picker.pickImage(
                        source: ImageSource.gallery,
                        maxWidth: 1000,
                        maxHeight: 1000,
                        imageQuality: 85,
                      );
                      if (single != null && _selectedImages.length < 5) {
                        setState(() => _selectedImages.add(single));
                      }
                    } catch (_) {
                      _showErrorSnackBar('failed_pick_images_generic'.tr());
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _removeImage(int index) {
    setState(() => _selectedImages.removeAt(index));
  }

  void _addTag() {
    if (_tagsController.text.trim().isNotEmpty) {
      setState(() {
        _tags.add(_tagsController.text.trim());
        _tagsController.clear();
      });
    }
  }

  void _removeTag(int index) {
    setState(() => _tags.removeAt(index));
  }

  void _addIngredient() {
    if (_ingredientsController.text.trim().isNotEmpty) {
      setState(() {
        _ingredients.add(_ingredientsController.text.trim());
        _ingredientsController.clear();
      });
    }
  }

  void _removeIngredient(int index) {
    setState(() => _ingredients.removeAt(index));
  }

  Future<List<String>> _uploadImages(List<XFile> images) async {
    List<String> imageUrls = [];
    for (var image in images) {
      try {
        final bytes = await image.readAsBytes();
        final fileName =
            '${DateTime.now().millisecondsSinceEpoch}_${image.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}';
        final ref = FirebaseStorage.instance
            .ref()
            .child('dishes')
            .child(fileName);

        String contentType = 'image/jpeg';
        if (image.name.toLowerCase().endsWith('.png')) {
          contentType = 'image/png';
        } else if (image.name.toLowerCase().endsWith('.webp')) {
          contentType = 'image/webp';
        }

        await ref.putData(bytes, SettableMetadata(contentType: contentType));
        final url = await ref.getDownloadURL();
        imageUrls.add(url);
      } catch (e) {
        DebugHelper.log('Error uploading image ${image.name}: $e');
      }
    }
    return imageUrls;
  }

  Future<Map<String, dynamic>> _getChefInfo(String userId) async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();

      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;
        String? name;
        if (userData['businessName'] != null &&
            userData['businessName'].toString().isNotEmpty) {
          name = userData['businessName'];
        } else if (userData['displayName'] != null &&
            userData['displayName'].toString().isNotEmpty) {
          name = userData['displayName'];
        } else if (userData['name'] != null &&
            userData['name'].toString().isNotEmpty) {
          name = userData['name'];
        }
        return {
          'name': name ?? 'Neighbour',
          'businessType': userData['businessType'] ?? 'home_chef',
        };
      }
    } catch (e) {
      DebugHelper.log('Error getting chef info: $e');
    }
    return {'name': 'Neighbour', 'businessType': 'home_chef'};
  }

  // ── Submit / Publish Action (PDF Page 10) ──
  Future<void> _submitProduct() async {
    if (!_formKey.currentState!.validate()) {
      _showErrorSnackBar('please_fill_required_fields'.tr());
      return;
    }

    if (_selectedImages.isEmpty) {
      _showErrorSnackBar('images_required'.tr());
      return;
    }

    if (_structuredAddress == null) {
      _showErrorSnackBar('location_required_for_dish'.tr());
      return;
    }

    // Validate price if not sharing
    double price = 0.0;
    if (!_isSharing) {
      final parsed = double.tryParse(_priceController.text.trim());
      if (parsed == null || parsed <= 0) {
        _showErrorSnackBar('Please enter a valid price greater than 0 €');
        return;
      }
      price = parsed;
    }

    setState(() => _isUploading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        _showErrorSnackBar('authentication_required'.tr());
        setState(() => _isUploading = false);
        return;
      }

      // Upload images
      List<String> imageUrls = await _uploadImages(_selectedImages);

      final chefInfo = await _getChefInfo(user.uid);
      final chefName = chefInfo['name'] as String;
      final businessType = chefInfo['businessType'] as String;

      int quantity = int.tryParse(_quantityController.text.trim()) ?? 5;
      if (quantity < 1) quantity = 1;

      int prepTime = int.tryParse(_prepTimeController.text.trim()) ?? 15;

      Timestamp expirationDate;
      if (_expirationController.text.isNotEmpty) {
        try {
          final date =
              DateFormat('yyyy-MM-dd').parse(_expirationController.text);
          expirationDate = Timestamp.fromDate(date);
        } catch (_) {
          expirationDate = Timestamp.fromDate(
              DateTime.now().add(const Duration(days: 3)));
        }
      } else {
        expirationDate = Timestamp.fromDate(
            DateTime.now().add(const Duration(days: 3)));
      }

      // Resolve the most precise pickup point (street-level when possible)
      StructuredAddress publishAddress = _structuredAddress!;
      String geoPrecision = 'area';
      final precise = await LocationService().geocodeFullAddress(
        street: publishAddress.streetName,
        houseNumber: publishAddress.buildingNumber,
        postalCode: publishAddress.postalCode,
        city: publishAddress.city,
        countryCode: publishAddress.countryCode?.isNotEmpty == true
            ? publishAddress.countryCode
            : publishAddress.country,
      );
      if (precise != null && precise.precision == 'street') {
        publishAddress = publishAddress.copyWith(
          coordinates: GeoPoint(precise.lat, precise.lng),
        );
        geoPrecision = 'street';
        _structuredAddress = publishAddress;
      } else if (!LocationService.isValidCoordinates(
        publishAddress.coordinates.latitude,
        publishAddress.coordinates.longitude,
      )) {
        if (precise != null) {
          publishAddress = publishAddress.copyWith(
            coordinates: GeoPoint(precise.lat, precise.lng),
          );
          _structuredAddress = publishAddress;
        }
      }

      final hasValidCoords = LocationService.isValidCoordinates(
        publishAddress.coordinates.latitude,
        publishAddress.coordinates.longitude,
      );

      final dishData = {
        "chefID": user.uid,
        "chefName": chefName,
        "showAddressTitle": _showAddressTitle,
        "hideAddressTitle": !_showAddressTitle,
        "currency": "EUR",
        "name": _nameController.text.trim(),
        "description": _descController.text.trim(),
        "ingredients": _ingredients,
        "imageURLs": imageUrls,
        "price": price,
        "isSharing": _isSharing,
        "availabilityType": _isSharing ? "donate" : "sell",
        "category": _isSharing ? "share" : _selectedCategory,
        "cuisine": _selectedCuisine,
        "soldAs": _selectedSoldAs,
        "businessType": _isSharing ? "sharing" : businessType,
        if (_isSharing) "businessPillar": "share",
        if (_isSharing) "sellerBusinessType": businessType,
        "spiceLevel": _selectedSpiceLevel,
        "tags": _tags,

        // Structured address (preloaded from profile)
        "exactLocation": publishAddress.toFirestore(),
        if (publishAddress.postalCode?.trim().isNotEmpty == true)
          "postalCode": publishAddress.postalCode!.trim(),
        "city": publishAddress.city,
        "country": publishAddress.country,
        "countryCode": LocationService.normalizeCountryCode(
          publishAddress.countryCode?.isNotEmpty == true
              ? publishAddress.countryCode
              : publishAddress.country,
        ),
        if (hasValidCoords) "lat": publishAddress.coordinates.latitude,
        if (hasValidCoords) "lng": publishAddress.coordinates.longitude,
        if (hasValidCoords)
          "geo": GeoPoint(publishAddress.coordinates.latitude,
              publishAddress.coordinates.longitude),
        if (hasValidCoords) "geoPrecision": geoPrecision,

        "distanceKM": 0,
        "stock": quantity,
        "reservedCount": 0,
        "availableStock": _isDaily
            ? int.tryParse(_dailyQuantityController.text) ?? quantity
            : quantity,
        "quantityAvailable": quantity,
        "isAvailable": true,
        "isDaily": _isDaily,
        if (_isDaily)
          "dailyQuantity":
              int.tryParse(_dailyQuantityController.text) ?? quantity,
        "deliveryAvailable": _deliveryAvailable,
        "pickupAvailable": _pickupAvailable,
        "preparationTimeMins": prepTime,
        "ratingsAverage": 0.0,
        "ratingsCount": 0,
        "createdAt": FieldValue.serverTimestamp(),
        "expirationDate": expirationDate,
        "dietaryOptions": {
          "halal": _isHalal,
          "vegan": _isVegan,
          "vegetarian": _isVegetarian,
        },
        "allergies": {
          "peanuts": _hasPeanuts,
          "tree_nuts": _hasTreeNuts,
          "dairy": _hasDairy,
          "gluten": _hasGluten,
          "shellfish": _hasShellfish,
          "eggs": _hasEggs,
          "soy": _hasSoy,
          "fish": _hasFish,
          "sesame": _hasSesame,
          "mustard": _hasMustard,
          "sulfites": _hasSulfites,
          "celery": _hasCelery,
          "lupin": _hasLupin,
          "molluscs": _hasMolluscs,
        },
      };

      await FirebaseFirestore.instance.collection('dishes').add(dishData);

      // Track meals shared count on the chef profile
      try {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'sharesCount': FieldValue.increment(1),
          'mealsShared': FieldValue.increment(1),
        }, SetOptions(merge: true));
      } catch (e) {
        DebugHelper.log('Error updating chef mealsShared: $e');
      }

      _showSuccessSnackBar('food_published_success'.tr());

      await Future.delayed(const Duration(seconds: 1));

      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const OdluaLayout()),
        );
      }
    } catch (e) {
      DebugHelper.log('Error submitting dish: $e');
      _showErrorSnackBar('upload_failed'.tr());
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _selectExpirationDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 3)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (BuildContext context, Widget? child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: ColorScheme.light(
              primary: mainColor,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _expirationController.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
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
    });
  }

  List<String> _getSelectedAllergensList() {
    final list = <String>[];
    if (_hasPeanuts) list.add('peanuts');
    if (_hasTreeNuts) list.add('tree_nuts');
    if (_hasDairy) list.add('dairy');
    if (_hasGluten) list.add('gluten');
    if (_hasShellfish) list.add('shellfish');
    if (_hasEggs) list.add('eggs');
    if (_hasSoy) list.add('soy');
    if (_hasFish) list.add('fish');
    if (_hasSesame) list.add('sesame');
    if (_hasMustard) list.add('mustard');
    if (_hasSulfites) list.add('sulfites');
    if (_hasCelery) list.add('celery');
    if (_hasLupin) list.add('lupin');
    if (_hasMolluscs) list.add('molluscs');
    return list;
  }

  Future<void> _submitShareDish() async {
    final accepted = await LegalLinksHelper.ensureShareRulesAccepted(context);
    if (!accepted || !mounted) return;

    if (_nameController.text.trim().isEmpty) {
      _showErrorSnackBar('please_enter_dish_name'.tr());
      return;
    }
    if (!_containsNoAllergens && _selectedAllergensCount == 0) {
      _showErrorSnackBar('share_err_allergens'.tr());
      return;
    }
    if (_cookedDate.trim().isEmpty) {
      _showErrorSnackBar('share_err_date_made'.tr());
      return;
    }

    setState(() => _isUploading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        _showErrorSnackBar('authentication_required'.tr());
        setState(() => _isUploading = false);
        return;
      }

      List<String> imageUrls = [];
      if (_selectedImages.isNotEmpty) {
        try {
          imageUrls = await _uploadImages(_selectedImages);
        } catch (imgError) {
          DebugHelper.log('Image upload error: $imgError');
        }
      }
      // Photos kept from the menu dish come first.
      imageUrls = [..._prefilledImageUrls, ...imageUrls];
      if (imageUrls.isEmpty) {
        // High quality fallback homemade dish image if offline or upload denied
        imageUrls = [
          'https://images.unsplash.com/photo-1547592180-85f173990554?w=600&auto=format&fit=crop&q=80'
        ];
      }

      String chefName = user.displayName ?? '';
      try {
        final chefInfo = await _getChefInfo(user.uid);
        if (chefInfo['name'] != null &&
            (chefInfo['name'] as String).isNotEmpty &&
            chefInfo['name'] != 'Neighbour') {
          chefName = chefInfo['name'] as String;
        }
      } catch (_) {}
      if (chefName.isEmpty) {
        chefName = user.email?.split('@').first ?? 'Neighbour';
      }

      final loc = LocationService();
      if (_structuredAddress == null && !loc.hasLocation) {
        await loc.getCurrentLocation(
          silent: true,
          requestPermissionIfDenied: false,
        );
      }
      final structuredPostal = _structuredAddress?.postalCode?.trim() ?? '';
      final postal = structuredPostal.isNotEmpty
          ? structuredPostal
          : (loc.postalCode.isNotEmpty ? loc.postalCode : '');
      final structuredCity = _structuredAddress?.city.trim() ?? '';
      final city = structuredCity.isNotEmpty
          ? structuredCity
          : (loc.city.isNotEmpty ? loc.city : 'Frankfurt');
      double? lat = _structuredAddress?.coordinates.latitude;
      double? lng = _structuredAddress?.coordinates.longitude;
      String geoPrecision = 'area';
      if (_structuredAddress != null) {
        final precise = await loc.geocodeFullAddress(
          street: _structuredAddress!.streetName,
          houseNumber: _structuredAddress!.buildingNumber,
          postalCode: postal,
          city: city,
          countryCode: _structuredAddress!.countryCode?.isNotEmpty == true
              ? _structuredAddress!.countryCode
              : _structuredAddress!.country,
        );
        if (precise != null && precise.precision == 'street') {
          lat = precise.lat;
          lng = precise.lng;
          geoPrecision = 'street';
        }
      }
      // Only fall back to live GPS when there is NO chosen address; otherwise we
      // would mix a saved city/postal code with unrelated GPS coordinates.
      if (!LocationService.isValidCoordinates(lat, lng)) {
        lat = null;
        lng = null;
        if (_structuredAddress == null) {
          lat = (loc.currentPosition?['latitude'] as num?)?.toDouble();
          lng = (loc.currentPosition?['longitude'] as num?)?.toDouble();
          // Live GPS fix (not manual / stale) is a precise pickup point
          if (loc.hasValidFreshLocation &&
              loc.currentPosition?['isManual'] != true) {
            geoPrecision = 'street';
          }
        }
      }
      final countryName = (_structuredAddress?.country.isNotEmpty == true)
          ? _structuredAddress!.country
          : loc.countryName;
      String countryCode = LocationService.normalizeCountryCode(
        _structuredAddress?.countryCode?.isNotEmpty == true
            ? _structuredAddress!.countryCode
            : (_structuredAddress?.country ?? loc.countryCode),
      );
      if (!LocationService.isValidCoordinates(lat, lng)) {
        final fallbackQuery = [
          if (postal.isNotEmpty) postal,
          if (city.isNotEmpty) city,
        ].join(' ');
        final resolved = await loc.resolveQueryCoordinates(
          fallbackQuery,
          countryCode: countryCode,
        );
        if (resolved != null) {
          lat = resolved.lat;
          lng = resolved.lng;
        }
      }
      if (countryCode.isEmpty) {
        countryCode = LocationService.inferCountryCodeFromCoords(lat, lng);
      }
      if (countryCode.isEmpty) {
        countryCode = LocationService.inferCountryCodeFromCity(city);
      }

      final isExchange = _shareType == 'exchange';

      final dishDoc = {
        "chefID": user.uid,
        "chefId": user.uid,
        "userId": user.uid,
        "chefName": chefName,
        "name": _nameController.text.trim(),
        "description": _descController.text.trim(),
        "ingredients": _ingredientsController.text.isNotEmpty
            ? _ingredientsController.text
                .split(RegExp(r'[,،\n]+'))
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : _ingredients,
        "imageURLs": imageUrls,
        if (widget.fromMenu != null) "fromMenuDishId": widget.fromMenu!.id,
        "category": "share",
        "businessType": "sharing",
        "businessPillar": "share",
        "cuisine": _selectedCuisine,
        "isSharing": true,
        "availabilityType": isExchange ? "exchange" : "donate",
        "price": 0.0,
        "currency": "EUR",
        "cookedDate": _cookedDate,
        "tags": [
          _cookedDate == 'today' ? 'cooked_today' : 'cooked_yesterday',
          isExchange ? 'exchange' : 'share',
          'share',
          'homemade',
        ],
        "stock": _sharePortions,
        "availableStock": _sharePortions,
        "quantityAvailable": _sharePortions,
        "reservedCount": 0,
        "portions": _sharePortions,
        "isAvailable": true,
        "allergens": _getSelectedAllergensList(),
        "allergies": {
          "peanuts": _hasPeanuts,
          "tree_nuts": _hasTreeNuts,
          "dairy": _hasDairy,
          "gluten": _hasGluten,
          "shellfish": _hasShellfish,
          "eggs": _hasEggs,
          "soy": _hasSoy,
          "fish": _hasFish,
          "sesame": _hasSesame,
          "mustard": _hasMustard,
          "sulfites": _hasSulfites,
          "celery": _hasCelery,
          "lupin": _hasLupin,
          "molluscs": _hasMolluscs,
        },
        "containsNoAllergens": _containsNoAllergens,
        "isHalal": _isHalal,
        "isVegan": _isVegan,
        "isVegetarian": _isVegetarian,
        "isDaily": _repeatDaily,
        "postalCode": postal,
        "city": city,
        if (countryName.isNotEmpty) "country": countryName,
        if (countryCode.isNotEmpty) "countryCode": countryCode,
        if (lat != null && lng != null) "lat": lat,
        if (lat != null && lng != null) "lng": lng,
        if (lat != null && lng != null) "geo": GeoPoint(lat, lng),
        if (lat != null && lng != null) "geoPrecision": geoPrecision,
        "location": {
          "city": city,
          "postalCode": postal,
          if (countryName.isNotEmpty) "country": countryName,
          if (countryCode.isNotEmpty) "countryCode": countryCode,
          if (lat != null) "latitude": lat,
          if (lng != null) "longitude": lng,
        },
        if (_structuredAddress != null)
          "exactLocation": _structuredAddress!.toFirestore(),
        "deliveryAvailable": false,
        "pickupAvailable": true,
        "preparationTimeMins": 15,
        "ratingsAverage": 0.0,
        "ratingsCount": 0,
        "hideAddressTitle": true,
        "showAddressTitle": false,
        "createdAt": FieldValue.serverTimestamp(),
        "expirationDate":
            Timestamp.fromDate(DateTime.now().add(const Duration(days: 3))),
        "expiresAt":
            Timestamp.fromDate(DateTime.now().add(const Duration(days: 3))),
      };

      await FirebaseFirestore.instance.collection('dishes').add(dishDoc);

      // Track meals shared count on the user profile
      try {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'sharesCount': FieldValue.increment(1),
          'mealsShared': FieldValue.increment(1),
        }, SetOptions(merge: true));
      } catch (e) {
        DebugHelper.log('Error updating user mealsShared: $e');
      }

      _showSuccessSnackBar('meal_shared_successfully'.tr());
      await Future.delayed(const Duration(milliseconds: 600));

      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        OdluaCubit.get(context).changeBottomNavBar(0);
      }
    } catch (e) {
      DebugHelper.log('Error sharing meal: $e');
      _showErrorSnackBar('upload_failed'.tr());
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Widget _buildSellerModeSwitcher() {
    // Item 11: In free version, for Taste show only Taste + Story; for Discover show only Discover + Story
    final isTasteBusiness = _sellerBusinessType == 'cultural_restaurant' || _sellerBusinessType == 'bakery' || _sellerBusinessType == 'taste' || _sellerBusinessType == 'home_chef';
    final isDiscoverBusiness = _sellerBusinessType == 'artisanal' || _sellerBusinessType == 'farm' || _sellerBusinessType == 'producer' || _sellerBusinessType == 'shop' || _sellerBusinessType == 'discover';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          if (isTasteBusiness || (!isTasteBusiness && !isDiscoverBusiness))
            Expanded(
              child: _buildModeTab(
                mode: 'taste',
                icon: Iconsax.cup,
                title: 'Taste'.tr(),
                color: const Color(0xFFD97706),
              ),
            ),
          if (isDiscoverBusiness)
            Expanded(
              child: _buildModeTab(
                mode: 'discover',
                icon: Iconsax.shop,
                title: 'Discover'.tr(),
                color: const Color(0xFF276A3C),
              ),
            ),
          Expanded(
            child: GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CreateStoryScreen()),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Iconsax.camera, size: 14, color: Colors.grey),
                    const SizedBox(width: 4),
                    Text(
                      'Story'.tr(),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeTab({
    required String mode,
    required IconData icon,
    required String title,
    required Color color,
  }) {
    final isSelected = _selectedMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _selectedMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 1))]
              : null,
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: isSelected ? const Color(0xFF173B2F) : Colors.grey),
            const SizedBox(width: 4),
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? const Color(0xFF173B2F) : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSharePhotoPicker() {
    if (_selectedImages.isEmpty && _prefilledImageUrls.isEmpty) {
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
          ..._prefilledImageUrls.asMap().entries.map((entry) {
            return Container(
              width: 96,
              height: 96,
              margin: const EdgeInsetsDirectional.only(end: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(entry.value, fit: BoxFit.cover, cacheWidth: 300),
                  ),
                  PositionedDirectional(
                    top: 4,
                    end: 4,
                    child: GestureDetector(
                      onTap: () => setState(() => _prefilledImageUrls.removeAt(entry.key)),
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
          ..._selectedImages.asMap().entries.map((entry) {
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
                      onTap: () => _removeImage(idx),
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
          if (_selectedImages.length + _prefilledImageUrls.length < 5)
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
                      '${_selectedImages.length}/5',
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

  Widget _buildShareMealForm() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPad = screenWidth < 360 ? 12.0 : 16.0;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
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

    return SafeArea(
      top: false,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            horizontalPad,
            12,
            horizontalPad,
            24 + bottomInset,
          ),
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
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                onPressed: _sharePortions > 1
                                    ? () => setState(() => _sharePortions--)
                                    : null,
                                icon: const Icon(Icons.remove,
                                    size: 20, color: Color(0xFF173B2F)),
                                padding: const EdgeInsets.all(6),
                                constraints: const BoxConstraints(),
                              ),
                              Text(
                                '$_sharePortions',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF173B2F),
                                ),
                              ),
                              IconButton(
                                onPressed: _sharePortions < 9
                                    ? () => setState(() => _sharePortions++)
                                    : null,
                                icon: const Icon(Icons.add,
                                    size: 20, color: Color(0xFF173B2F)),
                                padding: const EdgeInsets.all(6),
                                constraints: const BoxConstraints(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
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
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Container(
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
                                  onTap: () =>
                                      setState(() => _shareType = 'free'),
                                  child: Container(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 10),
                                    decoration: BoxDecoration(
                                      color: _shareType == 'free'
                                          ? const Color(0xFF173B2F)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'Share',
                                        maxLines: 1,
                                        style: TextStyle(
                                          color: _shareType == 'free'
                                              ? Colors.white
                                              : const Color(0xFF173B2F),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () =>
                                      setState(() => _shareType = 'exchange'),
                                  child: Container(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 10),
                                    decoration: BoxDecoration(
                                      color: _shareType == 'exchange'
                                          ? const Color(0xFF173B2F)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'Exchange',
                                        maxLines: 1,
                                        style: TextStyle(
                                          color: _shareType == 'exchange'
                                              ? Colors.white
                                              : const Color(0xFF173B2F),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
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
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 10),
                        decoration: BoxDecoration(
                          color: _containsNoAllergens
                              ? const Color(0xFF173B2F)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _containsNoAllergens
                                ? const Color(0xFF173B2F)
                                : Colors.grey.shade300,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Contains none',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _containsNoAllergens
                                  ? Colors.white
                                  : const Color(0xFF173B2F),
                            ),
                          ),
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
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 10),
                        decoration: BoxDecoration(
                          color: !_containsNoAllergens &&
                                  _selectedAllergensCount > 0
                              ? const Color(0xFF173B2F)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: !_containsNoAllergens &&
                                    _selectedAllergensCount > 0
                                ? const Color(0xFF173B2F)
                                : Colors.grey.shade300,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            !_containsNoAllergens && _selectedAllergensCount > 0
                                ? 'Allergens ($_selectedAllergensCount)'
                                : 'Select allergens',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: !_containsNoAllergens &&
                                      _selectedAllergensCount > 0
                                  ? Colors.white
                                  : const Color(0xFF173B2F),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // 4b. Required Date made (Today / Yesterday)
            Text(
              'share_field_date_made'.tr(),
              style: const TextStyle(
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
                    onTap: () => setState(() => _cookedDate = 'today'),
                    child: Container(
                      height: 46,
                      decoration: BoxDecoration(
                        color: _cookedDate == 'today'
                            ? const Color(0xFF173B2F)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _cookedDate == 'today'
                              ? const Color(0xFF173B2F)
                              : Colors.grey.shade300,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'cooked_today'.tr(),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _cookedDate == 'today'
                              ? Colors.white
                              : const Color(0xFF173B2F),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _cookedDate = 'yesterday'),
                    child: Container(
                      height: 46,
                      decoration: BoxDecoration(
                        color: _cookedDate == 'yesterday'
                            ? const Color(0xFF173B2F)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _cookedDate == 'yesterday'
                              ? const Color(0xFF173B2F)
                              : Colors.grey.shade300,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'cooked_yesterday'.tr(),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _cookedDate == 'yesterday'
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

            // 6. More Details (Optional) (Page 8 #7)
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
                            'Description & region',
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
                          const SizedBox(height: 14),
                          Text(
                            'ingredients'.tr(),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF173B2F),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _ingredientsController,
                            maxLines: 2,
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

            // 7. Bottom CTA Button (Page 8 #8)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 50),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isUploading ? null : _submitShareDish,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF173B2F),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    elevation: 1,
                  ),
                  child: _isUploading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2.5),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Iconsax.heart,
                                  color: Colors.white, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'share_with_neighbours'.tr(),
                                maxLines: 1,
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ),
            SizedBox(height: MediaQuery.viewPaddingOf(context).bottom + 20),
          ],
        ),
      ),
    ),
  );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F0),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, size: 24, color: Color(0xFF173B2F)),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              OdluaCubit.get(context).changeBottomNavBar(0);
            }
          },
        ),
        title: Text(
          'share_a_meal'.tr(),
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
      ),
      body: (!_isSeller || _selectedMode == 'share')
          ? _buildShareMealForm()
          : _buildSellerProductForm(),
    );
  }

  Widget _buildSellerProductForm() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPad = screenWidth < 360 ? 12.0 : 16.0;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return SafeArea(
      top: false,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            horizontalPad,
            16,
            horizontalPad,
            24 + bottomInset,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Mode Switcher for Sellers
              if (_isSeller) ...[
                _buildSellerModeSwitcher(),
                const SizedBox(height: 16),
              ],

              // ── SELLER PROFILE INFO BANNER (if active) ──
              if (_sellerBusinessName != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: mainColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: mainColor.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _sellerBusinessType == 'cultural_restaurant'
                            ? Iconsax.shop
                            : Iconsax.user_tag,
                        size: 18,
                        color: mainColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Listing for: $_sellerBusinessName (${_sellerBusinessType.replaceAll('_', ' ').toUpperCase()})',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: mainColor,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

              // ── 1. PHOTOS (Required) ──
              _buildSectionTitle('product_images'.tr()),
              const SizedBox(height: 10),
              _buildImagePicker(),
              const SizedBox(height: 24),

              // ── 2. FOOD TITLE & DESCRIPTION ──
              _buildSectionTitle('basic_information'.tr()),
              const SizedBox(height: 10),
              _buildWhiteCard([
                _buildFormField(
                  controller: _nameController,
                  label: 'dish_name'.tr(),
                  icon: Iconsax.coffee,
                  validator: (value) =>
                      value == null || value.trim().isEmpty ? 'please_enter_dish_name'.tr() : null,
                ),
                const SizedBox(height: 14),
                _buildFormField(
                  controller: _descController,
                  label: 'description'.tr(),
                  icon: Iconsax.document_text,
                  maxLines: 2,
                ),
              ]),
              const SizedBox(height: 24),

              // ── 3. MENU SECTION / CATEGORY (Task 29 & 30) ──
              _buildSectionTitle(_selectedMode == 'discover' ? 'product_type'.tr() : 'menu_section'.tr()),
              const SizedBox(height: 10),
              _buildWhiteCard([
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: (_selectedMode == 'discover'
                          ? _discoverCategories
                          : (_sellerBusinessType == 'bakery'
                              ? _bakerySections
                              : _restaurantSections))
                      .map((cat) {
                    final isSelected = _selectedCategory == cat['key'];
                    return ChoiceChip(
                      label: Text('${cat['icon']} ${cat['label']!.tr()}'),
                      selected: isSelected,
                      selectedColor: mainColor,
                      backgroundColor: Colors.grey.shade100,
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : Colors.black87,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        fontSize: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isSelected
                              ? mainColor
                              : Colors.grey.shade300,
                        ),
                      ),
                      onSelected: (val) {
                        if (val) setState(() => _selectedCategory = cat['key']!);
                      },
                    );
                  }).toList(),
                ),
              ]),
              const SizedBox(height: 24),

              // ── 4. CULTURAL REGION (Task 19: 7 regions as text, no flags) ──
              _buildSectionTitle('choose_region'.tr()),
              const SizedBox(height: 10),
              _buildWhiteCard([
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _culturalRegions.map((regionKey) {
                      final isSelected = _selectedCuisine == regionKey;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(regionKey.tr()),
                          selected: isSelected,
                          selectedColor: mainColor,
                          backgroundColor: Colors.grey.shade100,
                          labelStyle: TextStyle(
                            color: isSelected ? Colors.white : Colors.black87,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: isSelected
                                  ? mainColor
                                  : Colors.grey.shade300,
                            ),
                          ),
                          onSelected: (val) {
                            if (val) setState(() => _selectedCuisine = regionKey);
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ]),
              const SizedBox(height: 24),

              // ── 5. PRICING & SOLD AS ──
              _buildSectionTitle('sold_as'.tr()),
              const SizedBox(height: 10),
              _buildWhiteCard([
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Price input
                    Expanded(
                      flex: 5,
                      child: TextFormField(
                        controller: _priceController,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'price_in_eur'.tr(),
                          prefixIcon: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              '€',
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black54),
                            ),
                          ),
                          prefixIconConstraints:
                              const BoxConstraints(minWidth: 0, minHeight: 0),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                          filled: true,
                          fillColor: backgroundColor,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Enter price';
                          }
                          final p = double.tryParse(value.trim());
                          if (p == null || p <= 0) return 'Invalid price';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Sold As dropdown
                    Expanded(
                      flex: 6,
                      child: DropdownButtonFormField<String>(
                        initialValue: _selectedSoldAs,
                        decoration: InputDecoration(
                          labelText: 'sold_as'.tr(),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                          filled: true,
                          fillColor: backgroundColor,
                        ),
                        items: _soldAsUnits.map((u) {
                          return DropdownMenuItem<String>(
                            value: u['key'],
                            child: Text(u['label']!.tr(),
                                style: const TextStyle(fontSize: 13)),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedSoldAs = val);
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),
                // Quantity Available
                Row(
                  children: [
                    Expanded(
                      child: _buildFormField(
                        controller: _quantityController,
                        label: 'quantity'.tr(),
                        icon: Iconsax.note_1,
                        keyboardType: TextInputType.number,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'please_enter_quantity'.tr();
                          }
                          final q = int.tryParse(value.trim());
                          if (q == null || q < 1) return 'min_quantity_error'.tr();
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
              ]),
              const SizedBox(height: 24),

              // ── 6. SPICE LEVEL (PDF Page 9) ──
              _buildSectionTitle('spice_level'.tr()),
              const SizedBox(height: 10),
              _buildWhiteCard([
                Row(
                  children: [
                    _buildSpiceOption('none', 'not_spicy'.tr(), '🟢'),
                    const SizedBox(width: 8),
                    _buildSpiceOption('mild', 'mild'.tr(), '🟡'),
                    const SizedBox(width: 8),
                    _buildSpiceOption('spicy', 'spicy'.tr(), '🌶️'),
                  ],
                ),
              ]),
              const SizedBox(height: 24),

              // ── 7. ALLERGENS & DIETARY (PDF Page 9-10) ──
              _buildSectionTitle('dietary_options'.tr()),
              const SizedBox(height: 10),
              _buildWhiteCard([
                // Dietary Chips
                Row(
                  children: [
                    Expanded(
                      child: _buildDietaryChip('halal'.tr(), '☪️', _isHalal,
                          (v) => setState(() => _isHalal = v)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildDietaryChip('vegan'.tr(), '🌱', _isVegan,
                          (v) => setState(() => _isVegan = v)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildDietaryChip('vegetarian'.tr(), '🥬', _isVegetarian,
                          (v) => setState(() => _isVegetarian = v)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Allergen selector modal button
                InkWell(
                  onTap: _showAllergensBottomSheet,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: _selectedAllergensCount > 0
                          ? Colors.amber.shade50
                          : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _selectedAllergensCount > 0
                            ? Colors.amber.shade400
                            : Colors.grey.shade200,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Iconsax.warning_2,
                          color: _selectedAllergensCount > 0
                              ? Colors.amber.shade800
                              : Colors.grey,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'allergens_declared'.tr(),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                              Text(
                                _selectedAllergensCount > 0
                                    ? '$_selectedAllergensCount allergen(s) selected'
                                    : 'no_allergens_declared'.tr(),
                                style: TextStyle(
                                    fontSize: 11,
                                    color: _selectedAllergensCount > 0
                                        ? Colors.amber.shade900
                                        : Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          'select_allergens'.tr(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: mainColor,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.chevron_right,
                            size: 16, color: mainColor),
                      ],
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 24),

              // ── 8. PICKUP LOCATION (Preloaded from Profile, Zero Repetition) ──
              _buildSectionTitle('location'.tr()),
              const SizedBox(height: 10),
              _buildWhiteCard([
                if (_structuredAddress != null && !_showManualLocationPicker) ...[
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: mainColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Iconsax.location5,
                            color: mainColor, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    'pickup_address_saved'.tr(),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.green.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Saved',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.green.shade700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _structuredAddress!.formattedAddress.isNotEmpty
                                  ? _structuredAddress!.formattedAddress
                                  : '${_structuredAddress!.streetName}, ${_structuredAddress!.city}',
                              style: TextStyle(
                                  fontSize: 13, color: Colors.grey.shade700),
                            ),
                            if (_sellerOperatingSchedule != null &&
                                _sellerOperatingSchedule!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'Schedule: $_sellerOperatingSchedule',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey.shade500),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        setState(() => _showManualLocationPicker = true);
                      },
                      icon: const Icon(Icons.edit_location_alt_outlined, size: 16),
                      label: Text(
                        'use_custom_address'.tr(),
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: mainColor,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ] else ...[
                  LocationSelectorWidget(
                    initialAddress: _structuredAddress,
                    onAddressComplete: (address) {
                      setState(() => _structuredAddress = address);
                    },
                  ),
                  if (_hasProfileAddress) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          setState(() => _showManualLocationPicker = false);
                        },
                        child: Text(
                          'revert_profile_address'.tr(),
                          style: TextStyle(
                              fontSize: 12, color: mainColor),
                        ),
                      ),
                    ),
                  ],
                ],
              ]),
              const SizedBox(height: 24),

              // ── 9. ADVANCED OPTIONS (Collapsible) ──
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    initiallyExpanded: _isAdvancedExpanded,
                    onExpansionChanged: (exp) =>
                        setState(() => _isAdvancedExpanded = exp),
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: mainColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.tune_rounded, color: mainColor),
                    ),
                    title: Text(
                      'advanced_options'.tr(),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                    subtitle: Text(
                      '${'prep_time'.tr()}, daily refresh, delivery & tags',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Divider(height: 24),

                            // Daily Auto-Refresh
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Icon(Iconsax.refresh,
                                          color: mainColor),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'daily_refresh'.tr(),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                              ),
                                            ),
                                            Text(
                                              'daily_refresh_hint'.tr(),
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Switch.adaptive(
                                        value: _isDaily,
                                        activeTrackColor: mainColor,
                                        activeThumbColor: Colors.white,
                                        onChanged: (val) {
                                          setState(() {
                                            _isDaily = val;
                                            if (val) {
                                              _dailyQuantityController.text =
                                                  _quantityController.text;
                                            }
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                  if (_isDaily) ...[
                                    const SizedBox(height: 10),
                                    _buildFormField(
                                      controller: _dailyQuantityController,
                                      label: 'daily_quantity'.tr(),
                                      icon: Iconsax.note_1,
                                      keyboardType: TextInputType.number,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Delivery and Pickup Toggles
                            Row(
                              children: [
                                Expanded(
                                  child: _buildTogglePill(
                                    'delivery'.tr(),
                                    Iconsax.truck,
                                    _deliveryAvailable,
                                    (v) => setState(() => _deliveryAvailable = v),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildTogglePill(
                                    'pickup'.tr(),
                                    Iconsax.shop,
                                    _pickupAvailable,
                                    (v) => setState(() => _pickupAvailable = v),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Preparation Time & Expiration Date
                            Row(
                              children: [
                                Expanded(
                                  child: _buildFormField(
                                    controller: _prepTimeController,
                                    label: 'prep_time_mins'.tr(),
                                    icon: Iconsax.timer,
                                    keyboardType: TextInputType.number,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _expirationController,
                                    readOnly: true,
                                    onTap: _selectExpirationDate,
                                    decoration: InputDecoration(
                                      labelText: 'expiration_date'.tr(),
                                      prefixIcon: Icon(Iconsax.calendar_1,
                                          color: mainColor),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(16),
                                        borderSide:
                                            BorderSide(color: Colors.grey.shade300),
                                      ),
                                      filled: true,
                                      fillColor: backgroundColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Ingredients Input
                            _buildSectionTitle('ingredients'.tr()),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _ingredientsController,
                              decoration: InputDecoration(
                                hintText: 'add_ingredients_hint'.tr(),
                                suffixIcon: IconButton(
                                  icon: Icon(Icons.add,
                                      color: mainColor),
                                  onPressed: _addIngredient,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                filled: true,
                                fillColor: backgroundColor,
                              ),
                              onSubmitted: (_) => _addIngredient(),
                            ),
                            if (_ingredients.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children:
                                    _ingredients.asMap().entries.map((entry) {
                                  return Chip(
                                    label: Text(entry.value),
                                    deleteIcon:
                                        const Icon(Icons.close, size: 14),
                                    onDeleted: () =>
                                        _removeIngredient(entry.key),
                                    backgroundColor: mainColor
                                        .withValues(alpha: 0.1),
                                  );
                                }).toList(),
                              ),
                            ],
                            const SizedBox(height: 16),

                            // Tags Input
                            _buildSectionTitle('tags'.tr()),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _tagsController,
                              decoration: InputDecoration(
                                hintText: 'add_tags_hint'.tr(),
                                suffixIcon: IconButton(
                                  icon: Icon(Icons.add,
                                      color: mainColor),
                                  onPressed: _addTag,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                filled: true,
                                fillColor: backgroundColor,
                              ),
                              onSubmitted: (_) => _addTag(),
                            ),
                            if (_tags.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: _tags.asMap().entries.map((entry) {
                                  return Chip(
                                    label: Text(entry.value),
                                    deleteIcon:
                                        const Icon(Icons.close, size: 14),
                                    onDeleted: () =>
                                        _removeTag(entry.key),
                                    backgroundColor: mainColor
                                        .withValues(alpha: 0.1),
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),

              // ── 10. PUBLISH BUTTON (PDF Page 10) ──
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isUploading ? null : _submitProduct,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: mainColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 2,
                  ),
                  child: _isUploading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 3,
                          ),
                        )
                      : Text(
                          'publish'.tr(),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  // ── Helper Widgets ──
  Widget _buildSectionTitle(String title) => Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: Colors.black87,
        ),
      );

  Widget _buildWhiteCard(List<Widget> children) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );

  Widget _buildSpiceOption(String key, String label, String icon) {
    final isSelected = _selectedSpiceLevel == key;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedSpiceLevel = key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            color: isSelected
                ? mainColor.withValues(alpha: 0.12)
                : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? mainColor
                  : Colors.grey.shade300,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Text(icon, style: const TextStyle(fontSize: 18)),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? mainColor : Colors.black87,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDietaryChip(
      String label, String icon, bool isSelected, Function(bool) onToggle) {
    return GestureDetector(
      onTap: () => onToggle(!isSelected),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? mainColor.withValues(alpha: 0.12)
              : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? mainColor : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(icon, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? mainColor : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTogglePill(
      String label, IconData icon, bool isSelected, Function(bool) onToggle) {
    return GestureDetector(
      onTap: () => onToggle(!isSelected),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? mainColor.withValues(alpha: 0.1)
              : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? mainColor : Colors.grey.shade300,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 16,
                  color: isSelected ? mainColor : Colors.grey.shade600),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? mainColor : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImagePicker() => SizedBox(
        height: 130,
        child: Row(
          children: [
            GestureDetector(
              onTap: _pickImages,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: backgroundColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: mainColor.withValues(alpha: 0.4),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_a_photo,
                        color: mainColor, size: 30),
                    const SizedBox(height: 6),
                    Text(
                      'add_photos'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: mainColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${_selectedImages.length}/5',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _selectedImages.isEmpty
                  ? Container(
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Center(
                        child: Text(
                          'no_images_selected'.tr(),
                          style: const TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                      ),
                    )
                  : ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _selectedImages.length,
                      itemBuilder: (context, index) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: Stack(
                            children: [
                              Container(
                                width: 120,
                                height: 120,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  color: Colors.grey.shade200,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: kIsWeb
                                      ? Image.network(_selectedImages[index].path, cacheWidth: 600,
                                          fit: BoxFit.cover,
                                        )
                                      : Image.file(
                                          File(_selectedImages[index].path),
                                          fit: BoxFit.cover,
                                        ),
                                ),
                              ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: GestureDetector(
                                  onTap: () => _removeImage(index),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.7),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.close,
                                        size: 14, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      );

  Widget _buildFormField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
    bool enabled = true,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: mainColor),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: mainColor, width: 2),
        ),
        filled: true,
        fillColor: backgroundColor,
      ),
      validator: validator,
    );
  }
}
