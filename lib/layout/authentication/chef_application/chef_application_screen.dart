// ─────────────────────────────────────────
// Screen: ChefApplicationScreen
// Description: Multi-step business onboarding for users becoming sellers.
//              Step 1: Select Business Type (Home Chef, Bakery, Cultural Restaurant)
//              Step 2: Business details (Cuisine, Operating hours, Location, Payments)
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
import 'package:odlua/utils/location/widgets/location_selector_widget.dart';
import 'package:odlua/utils/models/structured_address_model.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/cubit/cubit.dart';

class ChefApplicationScreen extends StatefulWidget {
  final Map<String, dynamic>? userData;

  const ChefApplicationScreen({super.key, this.userData});

  @override
  State<ChefApplicationScreen> createState() => _ChefApplicationScreenState();
}

class _ChefApplicationScreenState extends State<ChefApplicationScreen> {
  int _currentStep = 0; // 0: Select Business Type, 1: Profile Details

  // Selected Business Type: 'cultural_restaurant', 'bakery', 'farm', 'beekeeper', 'producer', 'shop'
  String _selectedBusinessType = 'cultural_restaurant';

  final _formKey = GlobalKey<FormState>();
  final _businessNameController = TextEditingController();
  final _bioController = TextEditingController();
  final _pickupMinutesController = TextEditingController(text: '10-15 min');
  final _nextAvailableController = TextEditingController(text: 'Today, 17:00');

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

  final List<String> _selectedDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  final List<String> _allDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  final List<String> _selectedPayments = ['Cash', 'Card', 'Odlua Pay'];
  final List<String> _allPayments = ['Cash', 'Card', 'Odlua Pay'];

  final List<String> _selectedLanguages = ['العربية', 'Français', 'English'];
  final List<String> _allLanguages = ['العربية', 'Français', 'English', 'Deutsch'];

  StructuredAddress? _pickupAddress;
  bool _isSubmitting = false;
  String? _addressError;

  @override
  void initState() {
    super.initState();
    // Prefill name if available
    final initialName = widget.userData?['name'] ?? FirebaseAuth.instance.currentUser?.displayName;
    if (initialName != null && initialName.toString().isNotEmpty) {
      _businessNameController.text = initialName.toString();
    }
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    _bioController.dispose();
    _pickupMinutesController.dispose();
    _nextAvailableController.dispose();
    super.dispose();
  }

  Future<void> _submitApplication() async {
    setState(() => _addressError = null);

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_pickupAddress == null) {
      setState(() {
        _addressError = 'Please select your pickup location';
      });
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        _showErrorSnackbar('User not authenticated');
        return;
      }

      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'isChef': true,
        'businessType': _selectedBusinessType,
        'businessName': _businessNameController.text.trim(),
        'chefName': _businessNameController.text.trim(),
        'cuisine': _selectedCuisine,
        'bio': _bioController.text.trim(),
        'operatingSchedule': _selectedDays.join(', '),
        'nextAvailable': _nextAvailableController.text.trim(),
        'pickupMinutes': _pickupMinutesController.text.trim(),
        'pickupAddress': _pickupAddress!.toFirestore(),
        'acceptedPayments': _selectedPayments,
        'spokenLanguages': _selectedLanguages,
        'isVerified': true,
        'isPremium': false,
        'rating': 5.0,
        'reviewsCount': 0,
        'ordersCompletedCount': 0,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      _showSuccessSnackbar('Welcome to Odlua Sellers! Your profile is ready.');

      if (mounted) {
        OdluaCubit.get(context).getUserData();
      }

      await Future.delayed(const Duration(milliseconds: 800));
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(context, '/home', (route) => false);
      }
    } catch (e) {
      DebugHelper.log('Error creating seller profile: $e');
      _showErrorSnackbar('Failed to create seller profile: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showErrorSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showSuccessSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: mainColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87, size: 20),
          onPressed: () {
            if (_currentStep == 1) {
              setState(() => _currentStep = 0);
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: Text(
          _currentStep == 0 ? 'Start Selling' : 'Create Seller Profile',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _currentStep == 0 ? _buildStep1BusinessType() : _buildStep2ProfileDetails(),
      ),
    );
  }

  // ─────────────────────────────────────────
  // STEP 1: Select Business Type
  // ─────────────────────────────────────────
  Widget _buildStep1BusinessType() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Choose your business type',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111827),
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Select how you want to share your food with the Odlua community.',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade600, height: 1.4),
          ),
          const SizedBox(height: 24),

          // ── Taste Pillars (Restaurants & Bakeries) ──
          Text(
            'tab_taste'.tr(),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: mainColor,
            ),
          ),
          const SizedBox(height: 10),

          _buildBusinessTypeCard(
            type: 'cultural_restaurant',
            emoji: '🏛️',
            title: 'seller_type_restaurant'.tr(),
            description: 'Share your authentic cultural menu & heritage cuisine.',
          ),
          const SizedBox(height: 12),

          _buildBusinessTypeCard(
            type: 'bakery',
            emoji: '🥐',
            title: 'seller_type_bakery'.tr(),
            description: 'Sell your fresh bakes, pastries, desserts & sweet treats.',
          ),
          const SizedBox(height: 20),

          // ── Discover Pillars (Farms, Beekeepers, Producers & Shops) ──
          Text(
            'tab_discover'.tr(),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Color(0xFF6E9A5A),
            ),
          ),
          const SizedBox(height: 10),

          _buildBusinessTypeCard(
            type: 'farm',
            emoji: '🌾',
            title: 'seller_type_farm'.tr(),
            description: 'Offer fresh local produce, seasonal fruits & vegetables.',
          ),
          const SizedBox(height: 12),

          _buildBusinessTypeCard(
            type: 'beekeeper',
            emoji: '🐝',
            title: 'seller_type_beekeeper'.tr(),
            description: 'Pure local honey, honeycomb & natural bee products.',
          ),
          const SizedBox(height: 12),

          _buildBusinessTypeCard(
            type: 'producer',
            emoji: '🫒',
            title: 'seller_type_producer'.tr(),
            description: 'Handcrafted olive oils, cheeses, preserves & spices.',
          ),
          const SizedBox(height: 12),

          _buildBusinessTypeCard(
            type: 'shop',
            emoji: '🏪',
            title: 'seller_type_specialty_shop'.tr(),
            description: 'Imported ingredients, authentic pantry goods & deli items.',
          ),
          const SizedBox(height: 20),

          // Home Chef Community Notice
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFBEFD6),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF6D99E)),
            ),
            child: Row(
              children: [
                const Text('🧑‍🍳', style: TextStyle(fontSize: 24)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'home_chef_notice'.tr(),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF173B2F),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),

          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () {
                setState(() => _currentStep = 1);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: mainColor,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      'Continue',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusinessTypeCard({
    required String type,
    required String emoji,
    required String title,
    required String description,
    String? badge,
  }) {
    final isSelected = _selectedBusinessType == type;
    return GestureDetector(
      onTap: () => setState(() => _selectedBusinessType = type),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? mainColor : Colors.grey.shade200,
            width: isSelected ? 2.2 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected ? mainColor.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.03),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: isSelected ? mainColor.withValues(alpha: 0.1) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: Text(emoji, style: const TextStyle(fontSize: 28)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      if (badge != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: mainColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: mainColor),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600, height: 1.3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              isSelected ? Icons.check_circle_rounded : Icons.radio_button_off_rounded,
              color: isSelected ? mainColor : Colors.grey.shade400,
              size: 24,
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // STEP 2: Profile Details
  // ─────────────────────────────────────────
  Widget _buildStep2ProfileDetails() {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(20),
        physics: const BouncingScrollPhysics(),
        children: [
          // Business / Chef Name
          _buildFieldLabel('Business / Chef Name *'),
          TextFormField(
            controller: _businessNameController,
            decoration: _inputDecoration(
              hint: 'e.g. Fatima\'s Kitchen, Al Dar Restaurant',
              icon: Iconsax.shop,
            ),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter your business or chef name' : null,
          ),
          const SizedBox(height: 20),

          // Primary Cultural Region (Text only, 7 regions per Task 19)
          _buildFieldLabel('choose_region'.tr()),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _culturalRegions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final regionKey = _culturalRegions[index];
                final isSelected = _selectedCuisine == regionKey;
                return ChoiceChip(
                  label: Text(regionKey.tr()),
                  selected: isSelected,
                  selectedColor: mainColor,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : Colors.black87,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: isSelected ? mainColor : Colors.grey.shade300,
                    ),
                  ),
                  onSelected: (val) {
                    if (val) setState(() => _selectedCuisine = regionKey);
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 20),

          // Bio / Description
          _buildFieldLabel('About your kitchen / story'),
          TextFormField(
            controller: _bioController,
            maxLines: 3,
            decoration: _inputDecoration(
              hint: 'I cook traditional Algerian dishes with love, using family recipes passed down through generations...',
            ),
          ),
          const SizedBox(height: 20),

          // Pickup Location Setup (Once for all future dishes!)
          Row(
            children: [
              Expanded(child: _buildFieldLabel('Pickup Location *')),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'One-time setup',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.green.shade700),
                ),
              ),
            ],
          ),
          Text(
            'Your pickup address is saved here so you never have to re-enter it when adding food.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 8),
          LocationSelectorWidget(
            initialAddress: _pickupAddress,
            onAddressComplete: (address) {
              setState(() {
                _pickupAddress = address;
                _addressError = null;
              });
            },
          ),
          if (_addressError != null) ...[
            const SizedBox(height: 6),
            Text(_addressError!, style: TextStyle(color: Colors.red.shade600, fontSize: 12)),
          ],
          const SizedBox(height: 20),

          // Operating Days
          _buildFieldLabel('Usually Cooks / Open Days'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _allDays.map((day) {
              final isSelected = _selectedDays.contains(day);
              return FilterChip(
                label: Text(day),
                selected: isSelected,
                selectedColor: mainColor.withValues(alpha: 0.15),
                checkmarkColor: mainColor,
                backgroundColor: Colors.white,
                labelStyle: TextStyle(
                  color: isSelected ? mainColor : Colors.black87,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 12.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: isSelected ? mainColor : Colors.grey.shade300,
                  ),
                ),
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _selectedDays.add(day);
                    } else {
                      _selectedDays.remove(day);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // Pickup time estimate & Next available
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildFieldLabel('Pickup Time'),
                    TextFormField(
                      controller: _pickupMinutesController,
                      decoration: _inputDecoration(hint: '10-15 min', icon: Iconsax.clock),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildFieldLabel('Next Available'),
                    TextFormField(
                      controller: _nextAvailableController,
                      decoration: _inputDecoration(hint: 'Today, 17:00', icon: Iconsax.calendar),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Accepted Payment Methods
          _buildFieldLabel('Accepted Payment Methods'),
          Wrap(
            spacing: 8,
            children: _allPayments.map((p) {
              final isSelected = _selectedPayments.contains(p);
              return FilterChip(
                label: Text(p),
                selected: isSelected,
                selectedColor: mainColor.withValues(alpha: 0.15),
                checkmarkColor: mainColor,
                backgroundColor: Colors.white,
                labelStyle: TextStyle(
                  color: isSelected ? mainColor : Colors.black87,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: isSelected ? mainColor : Colors.grey.shade300),
                ),
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _selectedPayments.add(p);
                    } else if (_selectedPayments.length > 1) {
                      _selectedPayments.remove(p);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // Spoken Languages
          _buildFieldLabel('Languages Spoken'),
          Wrap(
            spacing: 8,
            children: _allLanguages.map((lang) {
              final isSelected = _selectedLanguages.contains(lang);
              return FilterChip(
                label: Text(lang),
                selected: isSelected,
                selectedColor: mainColor.withValues(alpha: 0.15),
                checkmarkColor: mainColor,
                backgroundColor: Colors.white,
                labelStyle: TextStyle(
                  color: isSelected ? mainColor : Colors.black87,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: isSelected ? mainColor : Colors.grey.shade300),
                ),
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _selectedLanguages.add(lang);
                    } else if (_selectedLanguages.length > 1) {
                      _selectedLanguages.remove(lang);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 32),

          // Submit Button
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : _submitApplication,
              style: ElevatedButton.styleFrom(
                backgroundColor: mainColor,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                    )
                  : const Text(
                      'Create Seller Profile',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: Color(0xFF374151),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({required String hint, IconData? icon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13.5),
      prefixIcon: icon != null ? Icon(icon, color: Colors.grey.shade500, size: 20) : null,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: mainColor, width: 1.8),
      ),
    );
  }
}
