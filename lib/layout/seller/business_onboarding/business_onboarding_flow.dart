// ─────────────────────────────────────────
// Screen: BusinessOnboardingFlow
// Description: Taste & Discover "Start selling" flow.
//   0  Intro (Sell on Odlua – choose Taste / Discover)
//   1  What kind of business?
//   2  About your business
//   3  How do you work?
//   4  Your documents
//   5  Almost done (review & send)
// After sending, the user lands on BusinessReviewStatusScreen.
// ─────────────────────────────────────────

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/seller/business_onboarding/business_application_service.dart';
import 'package:odlua/layout/seller/business_onboarding/business_review_status_screen.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/location/widgets/location_selector_widget.dart';
import 'package:odlua/utils/models/structured_address_model.dart';
import 'package:url_launcher/url_launcher.dart';

class BusinessOnboardingFlow extends StatefulWidget {
  final Map<String, dynamic>? userData;
  const BusinessOnboardingFlow({super.key, this.userData});

  /// Opens the right screen for the current user: the flow, or the
  /// review/approved screen if an application was already sent.
  static Future<void> open(BuildContext context, {Map<String, dynamic>? userData}) async {
    BusinessApplication? existing;
    try {
      existing = await BusinessApplicationService.instance.load();
    } catch (e) {
      DebugHelper.logError('Load business application failed: $e');
    }
    if (!context.mounted) return;
    final sent = existing != null &&
        existing.status != BusinessAppStatus.draft &&
        existing.status != BusinessAppStatus.rejected;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => sent
            ? const BusinessReviewStatusScreen()
            : BusinessOnboardingFlow(userData: userData),
      ),
    );
  }

  @override
  State<BusinessOnboardingFlow> createState() => _BusinessOnboardingFlowState();
}

class _BusinessOnboardingFlowState extends State<BusinessOnboardingFlow> {
  final _app = BusinessApplication();
  int _page = 0;
  bool _loading = true;
  bool _sending = false;
  String? _uploadingKey;

  final _nameCtrl = TextEditingController();
  final _ownerCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  StructuredAddress? _address;
  bool _showErrors = false;

  static const _regions = [
    'region_north_africa',
    'region_middle_east',
    'region_mediterranean',
    'region_asia',
    'region_africa',
    'region_latin_america',
    'region_europe',
  ];
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final u = widget.userData;
    final auth = FirebaseAuth.instance.currentUser;
    try {
      final saved = await BusinessApplicationService.instance.load();
      if (saved != null) {
        final m = saved.toMap();
        final restored = BusinessApplication.fromMap(m);
        _copyFrom(restored);
        if (saved.address != null) {
          try {
            _address = StructuredAddress.fromFirestore(saved.address!);
          } catch (_) {}
        }
        _page = saved.step.clamp(0, 5);
      }
    } catch (e) {
      DebugHelper.logError('Restore draft failed: $e');
    }

    if (_app.ownerName.isEmpty) {
      _app.ownerName = (u?['name'] ?? auth?.displayName ?? '').toString();
    }
    if (_app.phone.isEmpty) {
      _app.phone = (u?['phone'] ?? auth?.phoneNumber ?? '').toString();
    }
    if (_app.email.isEmpty) {
      _app.email = (u?['email'] ?? auth?.email ?? '').toString();
    }
    _nameCtrl.text = _app.businessName;
    _ownerCtrl.text = _app.ownerName;
    _phoneCtrl.text = _app.phone;
    _emailCtrl.text = _app.email;
    if (mounted) setState(() => _loading = false);
  }

  void _copyFrom(BusinessApplication s) {
    _app
      ..pillar = s.pillar
      ..businessType = s.businessType
      ..businessName = s.businessName
      ..ownerName = s.ownerName
      ..phone = s.phone
      ..email = s.email
      ..address = s.address
      ..addressText = s.addressText
      ..cuisines = s.cuisines
      ..pickup = s.pickup
      ..delivery = s.delivery
      ..deliveryRadiusKm = s.deliveryRadiusKm
      ..deliveryFee = s.deliveryFee
      ..minOrder = s.minOrder
      ..openDays = s.openDays
      ..openFrom = s.openFrom
      ..openTo = s.openTo
      ..payments = s.payments
      ..documents = s.documents
      ..acceptedTerms = s.acceptedTerms
      ..acceptedFoodSafety = s.acceptedFoodSafety
      ..acceptedFees = s.acceptedFees;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ownerCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  void _syncText() {
    _app
      ..businessName = _nameCtrl.text.trim()
      ..ownerName = _ownerCtrl.text.trim()
      ..phone = _phoneCtrl.text.trim()
      ..email = _emailCtrl.text.trim();
  }

  Future<void> _saveDraft() async {
    _syncText();
    _app.step = _page;
    try {
      await BusinessApplicationService.instance.saveDraft(_app);
    } catch (e) {
      DebugHelper.logError('Save draft failed: $e');
    }
  }

  void _goTo(int page) {
    FocusScope.of(context).unfocus();
    setState(() {
      _page = page;
      _showErrors = false;
    });
    unawaited(_saveDraft());
  }

  void _back() {
    if (_page == 0) {
      Navigator.pop(context);
    } else {
      _goTo(_page - 1);
    }
  }

  // ── Validation per step ────────────────────────────────────
  bool _validateAbout() {
    _syncText();
    return _app.businessName.isNotEmpty &&
        _app.ownerName.isNotEmpty &&
        _app.phone.isNotEmpty &&
        _address != null &&
        _app.cuisines.isNotEmpty;
  }

  bool _validateWork() =>
      (_app.pickup || _app.delivery) &&
      _app.openDays.isNotEmpty &&
      _app.payments.isNotEmpty;

  List<RequiredDocument> get _docs => requiredDocumentsFor(_app.businessType);

  bool get _docsComplete =>
      _docs.every((d) => _app.documents[d.key]?['url'] != null);

  bool get _agreementsComplete =>
      _app.acceptedTerms && _app.acceptedFoodSafety && _app.acceptedFees;

  void _continue() {
    switch (_page) {
      case 2:
        if (!_validateAbout()) {
          setState(() => _showErrors = true);
          boSnack(context, 'bo_err_fill_required'.tr());
          return;
        }
        break;
      case 3:
        if (!_validateWork()) {
          boSnack(context, 'bo_err_work'.tr());
          return;
        }
        break;
      case 4:
        if (!_docsComplete) {
          boSnack(context, 'bo_err_documents'.tr());
          return;
        }
        break;
    }
    _goTo(_page + 1);
  }

  Future<void> _send() async {
    if (!_agreementsComplete) {
      boSnack(context, 'bo_err_agree'.tr());
      return;
    }
    setState(() => _sending = true);
    try {
      _syncText();
      _app.step = 5;
      await BusinessApplicationService.instance.submit(_app);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const BusinessReviewStatusScreen()),
      );
    } catch (e) {
      DebugHelper.logError('Submit application failed: $e');
      if (mounted) boSnack(context, 'bo_err_send'.tr());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ── Documents ──────────────────────────────────────────────
  Future<void> _pickDocument(RequiredDocument doc) async {
    final source = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: BoColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined, color: BoColors.green),
                title: Text('bo_doc_take_photo'.tr()),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: BoColors.green),
                title: Text('bo_doc_from_gallery'.tr()),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined, color: BoColors.green),
                title: Text('bo_doc_pdf'.tr()),
                onTap: () => Navigator.pop(ctx, 'pdf'),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      Uint8ListHolder? file;
      if (source == 'pdf') {
        final res = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
          withData: true,
        );
        final f = res?.files.single;
        if (f?.bytes != null) file = Uint8ListHolder(f!.bytes!, f.name);
      } else {
        final x = await ImagePicker().pickImage(
          source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 2000,
          imageQuality: 85,
        );
        if (x != null) file = Uint8ListHolder(await x.readAsBytes(), x.name);
      }
      if (file == null || !mounted) return;

      if (file.bytes.lengthInBytes > 15 * 1024 * 1024) {
        boSnack(context, 'bo_err_file_too_big'.tr());
        return;
      }

      setState(() => _uploadingKey = doc.key);
      final meta = await BusinessApplicationService.instance.uploadDocument(
        docKey: doc.key,
        bytes: file.bytes,
        fileName: file.name,
      );
      _app.documents[doc.key] = meta;
      await _saveDraft();
    } catch (e) {
      DebugHelper.logError('Document upload failed: $e');
      // Show the technical reason too, so testers can report it.
      final reason = e is FirebaseException
          ? e.code
          : e is PlatformException
              ? e.code
              : e.runtimeType.toString();
      if (mounted) boSnack(context, '${'bo_err_upload'.tr()} ($reason)');
    } finally {
      if (mounted) setState(() => _uploadingKey = null);
    }
  }

  // ── Build ──────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: BoColors.bg,
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: BoColors.green))
            : AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: KeyedSubtree(
                  key: ValueKey(_page),
                  child: _buildPage(),
                ),
              ),
      ),
    );
  }

  Widget _buildPage() {
    switch (_page) {
      case 0:
        return _IntroPage(
          onClose: () => Navigator.pop(context),
          onPick: (pillar) {
            setState(() {
              _app.pillar = pillar;
              final current = businessTypeById(_app.businessType);
              if (current == null || current.pillar != pillar) {
                _app.businessType = kBusinessTypes
                    .firstWhere((t) => t.pillar == pillar && !t.restricted)
                    .id;
              }
            });
            _goTo(1);
          },
        );
      case 1:
        return _stepScaffold(step: 1, body: _typeStep(), onContinue: _continue);
      case 2:
        return _stepScaffold(step: 2, body: _aboutStep(), onContinue: _continue);
      case 3:
        return _stepScaffold(step: 3, body: _workStep(), onContinue: _continue);
      case 4:
        return _stepScaffold(step: 4, body: _documentsStep(), onContinue: _continue);
      default:
        return _stepScaffold(
          step: 5,
          body: _reviewStep(),
          buttonLabel: 'bo_send_for_review'.tr(),
          onContinue: _send,
          loading: _sending,
        );
    }
  }

  Widget _stepScaffold({
    required int step,
    required Widget body,
    required VoidCallback onContinue,
    String? buttonLabel,
    bool loading = false,
  }) {
    return SafeArea(
      child: Column(
        children: [
          BoStepHeader(step: step, onBack: _back),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: body,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: BoPrimaryButton(
              label: buttonLabel ?? 'continue'.tr(),
              onPressed: onContinue,
              loading: loading,
            ),
          ),
        ],
      ),
    );
  }

  // ── Step 1: Type ───────────────────────────────────────────
  Widget _typeStep() {
    final types = kBusinessTypes.where((t) => t.pillar == _app.pillar).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BoStepTitle(
          title: 'bo_type_title'.tr(),
          subtitle: 'bo_type_subtitle'.tr(),
        ),
        ...types.map((t) {
          final selected = _app.businessType == t.id;
          final disabled = t.restricted;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Opacity(
              opacity: disabled ? 0.5 : 1,
              child: BoCard(
                borderColor: selected ? BoColors.green : BoColors.border,
                borderWidth: selected ? 1.8 : 1,
                onTap: disabled
                    ? () => boSnack(context, 'bo_type_home_chef_sub'.tr(), error: false)
                    : () => setState(() => _app.businessType = t.id),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: BoColors.tasteTint,
                        shape: BoxShape.circle,
                      ),
                      child: Text(t.emoji, style: const TextStyle(fontSize: 20)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.titleKey.tr(),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: BoColors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            t.subtitleKey.tr(),
                            style: const TextStyle(fontSize: 12, color: BoColors.muted),
                          ),
                        ],
                      ),
                    ),
                    if (!disabled)
                      Icon(
                        selected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: selected ? BoColors.green : BoColors.muted,
                        size: 20,
                      ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  // ── Step 2: About ──────────────────────────────────────────
  Widget _aboutStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BoStepTitle(
          title: 'bo_about_title'.tr(),
          subtitle: 'bo_about_subtitle'.tr(),
        ),
        _field(_nameCtrl, 'bo_business_name'.tr(), hint: 'Al Dar'),
        const SizedBox(height: 10),
        _field(_ownerCtrl, 'bo_owner_name'.tr()),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, c) {
          final phone = _field(_phoneCtrl, 'bo_phone_private'.tr(),
              keyboard: TextInputType.phone, hint: '+49 170 …');
          final email = _field(_emailCtrl, 'bo_email'.tr(),
              keyboard: TextInputType.emailAddress, required: false);
          if (c.maxWidth < 340) {
            return Column(children: [phone, const SizedBox(height: 10), email]);
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: phone),
              const SizedBox(width: 10),
              Expanded(child: email),
            ],
          );
        }),
        const SizedBox(height: 10),
        BoCard(
          borderColor: _showErrors && _address == null ? Colors.red.shade300 : BoColors.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('bo_address'.tr(),
                  style: const TextStyle(fontSize: 11.5, color: BoColors.muted)),
              const SizedBox(height: 8),
              LocationSelectorWidget(
                initialAddress: _address,
                onAddressComplete: (a) {
                  setState(() {
                    _address = a;
                    _app.address = a.toFirestore();
                    _app.addressText = a.formattedAddress;
                  });
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _app.pillar == BusinessPillar.discover
                    ? 'bo_your_origin'.tr()
                    : 'bo_your_cuisine'.tr(),
                style: const TextStyle(fontSize: 11.5, color: BoColors.muted),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _regions.map((r) {
                  final sel = _app.cuisines.contains(r);
                  return BoChip(
                    label: r.tr(),
                    selected: sel,
                    onTap: () => setState(() {
                      if (sel) {
                        if (_app.cuisines.length > 1) _app.cuisines.remove(r);
                      } else {
                        _app.cuisines.add(r);
                      }
                    }),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController ctrl,
    String label, {
    String? hint,
    TextInputType? keyboard,
    bool required = true,
  }) {
    final hasError = _showErrors && required && ctrl.text.trim().isEmpty;
    return TextField(
      controller: ctrl,
      keyboardType: keyboard,
      onChanged: (_) {
        if (_showErrors) setState(() {});
      },
      style: const TextStyle(
          fontSize: 15, fontWeight: FontWeight.w600, color: BoColors.text),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(fontSize: 13, color: BoColors.muted),
        floatingLabelStyle: const TextStyle(fontSize: 13, color: BoColors.muted),
        filled: true,
        fillColor: BoColors.card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: hasError ? Colors.red.shade300 : BoColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: BoColors.green, width: 1.6),
        ),
      ),
    );
  }

  // ── Step 3: How do you work ────────────────────────────────
  Widget _workStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BoStepTitle(title: 'bo_work_title'.tr(), subtitle: 'bo_work_subtitle'.tr()),
        _toggleCard(
          title: 'bo_pickup'.tr(),
          subtitle: 'bo_pickup_sub'.tr(),
          value: _app.pickup,
          onChanged: (v) => setState(() => _app.pickup = v),
        ),
        const SizedBox(height: 10),
        _toggleCard(
          title: 'bo_delivery'.tr(),
          subtitle: 'bo_delivery_sub'.tr(),
          value: _app.delivery,
          onChanged: (v) => setState(() => _app.delivery = v),
          extra: _app.delivery
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _valueChip('bo_up_to_km'.tr(args: [_fmt(_app.deliveryRadiusKm)]),
                          () => _editNumber('bo_delivery_radius', _app.deliveryRadiusKm, 'km',
                              (v) => _app.deliveryRadiusKm = v)),
                      _valueChip('bo_fee'.tr(args: ['€${_fmt(_app.deliveryFee)}']),
                          () => _editNumber('bo_delivery_fee', _app.deliveryFee, '€',
                              (v) => _app.deliveryFee = v)),
                      _valueChip('bo_min_order'.tr(args: ['€${_fmt(_app.minOrder)}']),
                          () => _editNumber('bo_min_order_label', _app.minOrder, '€',
                              (v) => _app.minOrder = v)),
                    ],
                  ),
                )
              : null,
        ),
        const SizedBox(height: 10),
        BoCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('bo_opening_hours'.tr(),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
                    const SizedBox(height: 2),
                    Text(
                      '${_daysSummary()} · ${_app.openFrom}–${_app.openTo}',
                      style: const TextStyle(fontSize: 12, color: BoColors.muted),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: _editHours,
                style: OutlinedButton.styleFrom(
                  foregroundColor: BoColors.text,
                  side: const BorderSide(color: BoColors.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  visualDensity: VisualDensity.compact,
                ),
                child: Text('bo_edit'.tr()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('bo_payment_shop'.tr(),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final p in const ['cash', 'card'])
                    BoChip(
                      label: 'bo_pay_$p'.tr(),
                      selected: _app.payments.contains(p),
                      showCheck: true,
                      onTap: () => setState(() {
                        if (_app.payments.contains(p)) {
                          if (_app.payments.length > 1) _app.payments.remove(p);
                        } else {
                          _app.payments.add(p);
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text('bo_in_app_payment_later'.tr(),
                  style: const TextStyle(fontSize: 11.5, color: BoColors.muted)),
            ],
          ),
        ),
      ],
    );
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  String _daysSummary() {
    final idx = _app.openDays.map(_days.indexOf).where((i) => i >= 0).toList()..sort();
    if (idx.isEmpty) return '—';
    String label(int i) => 'bo_day_${_days[i].toLowerCase()}'.tr();
    var consecutive = true;
    for (var i = 1; i < idx.length; i++) {
      if (idx[i] != idx[i - 1] + 1) consecutive = false;
    }
    if (consecutive && idx.length > 2) return '${label(idx.first)}–${label(idx.last)}';
    return idx.map(label).join(', ');
  }

  Widget _toggleCard({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    Widget? extra,
  }) {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontSize: 12, color: BoColors.muted)),
                  ],
                ),
              ),
              Switch.adaptive(
                value: value,
                onChanged: onChanged,
                activeTrackColor: BoColors.sage,
                activeThumbColor: Colors.white,
              ),
            ],
          ),
          if (extra != null) extra,
        ],
      ),
    );
  }

  Widget _valueChip(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: BoColors.bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: BoColors.border),
        ),
        child: Text(label,
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600, color: BoColors.text)),
      ),
    );
  }

  Future<void> _editNumber(
      String titleKey, double current, String unit, void Function(double) apply) async {
    // The dialog owns its controller, so it is disposed only after the
    // closing animation ends (disposing it here crashed on Cancel).
    final result = await showDialog<double>(
      context: context,
      builder: (_) => _NumberDialog(title: titleKey.tr(), initial: _fmt(current), unit: unit),
    );
    if (!mounted) return;
    if (result != null && result >= 0) setState(() => apply(result));
  }

  Future<void> _editHours() async {
    final days = List<String>.from(_app.openDays);
    var from = _app.openFrom;
    var to = _app.openTo;

    TimeOfDay parse(String s) {
      final p = s.split(':');
      return TimeOfDay(hour: int.tryParse(p[0]) ?? 12, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
    }

    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BoColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('bo_opening_hours'.tr(),
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800, color: BoColors.text)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _days.map((d) {
                    final sel = days.contains(d);
                    return BoChip(
                      label: 'bo_day_${d.toLowerCase()}'.tr(),
                      selected: sel,
                      onTap: () => setSheet(() => sel ? days.remove(d) : days.add(d)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await showTimePicker(context: ctx, initialTime: parse(from));
                          if (t != null) setSheet(() => from = fmt(t));
                        },
                        child: Text('${'bo_from'.tr()} $from'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await showTimePicker(context: ctx, initialTime: parse(to));
                          if (t != null) setSheet(() => to = fmt(t));
                        },
                        child: Text('${'bo_to'.tr()} $to'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                BoPrimaryButton(
                  label: 'save'.tr(),
                  onPressed: days.isEmpty ? null : () => Navigator.pop(ctx, true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == true) {
      setState(() {
        _app.openDays = days;
        _app.openFrom = from;
        _app.openTo = to;
      });
    }
  }

  // ── Step 4: Documents ──────────────────────────────────────
  Widget _documentsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BoStepTitle(title: 'bo_docs_title'.tr(), subtitle: 'bo_docs_subtitle'.tr()),
        ..._docs.map((d) {
          final uploaded = _app.documents[d.key]?['url'] != null;
          final busy = _uploadingKey == d.key;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: BoCard(
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: uploaded ? BoColors.discTint : BoColors.shareTint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      uploaded ? Icons.check_rounded : Icons.arrow_upward_rounded,
                      color: uploaded ? BoColors.sage : BoColors.terracotta,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.titleKey.tr(),
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700, color: BoColors.text)),
                        const SizedBox(height: 2),
                        Text(
                          uploaded
                              ? '${d.subtitleKey.tr()} · ${'bo_uploaded'.tr()}'
                              : d.subtitleKey.tr(),
                          style: const TextStyle(fontSize: 11.5, color: BoColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: BoColors.green),
                        )
                      : uploaded
                          ? OutlinedButton(
                              onPressed: _uploadingKey == null ? () => _pickDocument(d) : null,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: BoColors.text,
                                side: const BorderSide(color: BoColors.border),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20)),
                                visualDensity: VisualDensity.compact,
                              ),
                              child: Text('bo_change'.tr()),
                            )
                          : ElevatedButton(
                              onPressed: _uploadingKey == null ? () => _pickDocument(d) : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: BoColors.green,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20)),
                                visualDensity: VisualDensity.compact,
                              ),
                              child: Text('bo_upload'.tr()),
                            ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline_rounded, size: 15, color: BoColors.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text('bo_docs_note'.tr(),
                  style: const TextStyle(fontSize: 11.5, color: BoColors.muted, height: 1.35)),
            ),
          ],
        ),
      ],
    );
  }

  // ── Step 5: Review ─────────────────────────────────────────
  Widget _reviewStep() {
    final type = businessTypeById(_app.businessType);
    final work = <String>[
      if (_app.pickup) '${'bo_pickup'.tr()} ✓',
      if (_app.delivery) 'bo_delivery_up_to'.tr(args: [_fmt(_app.deliveryRadiusKm)]),
    ].join(' · ');
    final docsDone = _docs.where((d) => _app.documents[d.key]?['url'] != null).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BoStepTitle(title: 'bo_review_title'.tr(), subtitle: 'bo_review_subtitle'.tr()),
        BoCard(
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    _app.businessName,
                    type?.titleKey.tr() ?? '',
                    if (_app.cuisines.isNotEmpty) _app.cuisines.first.tr(),
                  ].where((s) => s.isNotEmpty).join(' · '),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: BoColors.text),
                ),
                const SizedBox(height: 8),
                if ((_app.addressText ?? '').isNotEmpty) _reviewLine(_app.addressText!),
                if (work.isNotEmpty) _reviewLine(work),
                _reviewLine('bo_documents_count'.tr(args: ['$docsDone', '${_docs.length}'])),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => _goTo(2),
                    child: Text('bo_edit'.tr(),
                        style: const TextStyle(color: BoColors.green, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _checkRow(
          value: _app.acceptedTerms,
          onChanged: (v) => setState(() => _app.acceptedTerms = v),
          child: Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 13, color: BoColors.text, height: 1.35),
              children: [
                TextSpan(text: 'bo_agree_terms_prefix'.tr()),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: GestureDetector(
                    onTap: () => launchUrl(Uri.parse(LegalLinksHelper.sellersUrl),
                        mode: LaunchMode.externalApplication),
                    child: Text('bo_seller_terms'.tr(),
                        style: const TextStyle(
                            fontSize: 13,
                            color: BoColors.green,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.underline)),
                  ),
                ),
                TextSpan(text: 'bo_and'.tr()),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: GestureDetector(
                    onTap: () => launchUrl(Uri.parse(LegalLinksHelper.privacyUrl),
                        mode: LaunchMode.externalApplication),
                    child: Text('bo_privacy_policy'.tr(),
                        style: const TextStyle(
                            fontSize: 13,
                            color: BoColors.green,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.underline)),
                  ),
                ),
                const TextSpan(text: '.'),
              ],
            ),
          ),
        ),
        _checkRow(
          value: _app.acceptedFoodSafety,
          onChanged: (v) => setState(() => _app.acceptedFoodSafety = v),
          child: Text('bo_agree_food_safety'.tr(),
              style: const TextStyle(fontSize: 13, color: BoColors.text, height: 1.35)),
        ),
        _checkRow(
          value: _app.acceptedFees,
          onChanged: (v) => setState(() => _app.acceptedFees = v),
          child: Text('bo_agree_fees'.tr(),
              style: const TextStyle(fontSize: 13, color: BoColors.text, height: 1.35)),
        ),
      ],
    );
  }

  Widget _reviewLine(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text, style: const TextStyle(fontSize: 13, color: BoColors.text)),
      );

  Widget _checkRow({
    required bool value,
    required ValueChanged<bool> onChanged,
    required Widget child,
  }) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: value,
                onChanged: (v) => onChanged(v ?? false),
                activeColor: BoColors.green,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class Uint8ListHolder {
  final Uint8List bytes;
  final String name;
  Uint8ListHolder(this.bytes, this.name);
}

// ─────────────────────────────────────────
// Intro page: "Sell on Odlua"
// ─────────────────────────────────────────
class _NumberDialog extends StatefulWidget {
  final String title;
  final String initial;
  final String unit;
  const _NumberDialog({required this.title, required this.initial, required this.unit});

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final TextEditingController _ctrl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: BoColors.card,
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(suffixText: widget.unit),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text('cancel'.tr())),
        TextButton(
          onPressed: () =>
              Navigator.pop(context, double.tryParse(_ctrl.text.replaceAll(',', '.'))),
          child: Text('save'.tr()),
        ),
      ],
    );
  }
}

class _IntroPage extends StatelessWidget {
  final VoidCallback onClose;
  final ValueChanged<String> onPick;
  const _IntroPage({required this.onClose, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              SizedBox(
                height: 240 + top,
                width: double.infinity,
                child: Row(
                  children: [
                    Expanded(
                      child: Image.asset(
                        'assets/illustrations/category_row/hub_taste_photo.jpg',
                        fit: BoxFit.cover,
                        height: double.infinity,
                      ),
                    ),
                    Expanded(
                      child: Image.asset(
                        'assets/illustrations/category_row/hub_discover_photo.jpg',
                        fit: BoxFit.cover,
                        height: double.infinity,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.05),
                        Colors.black.withValues(alpha: 0.55),
                      ],
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                top: top + 10,
                start: 14,
                child: BoCircleButton(icon: Icons.close_rounded, onTap: onClose),
              ),
              PositionedDirectional(
                start: 18,
                bottom: 16,
                end: 18,
                child: Text(
                  'bo_sell_on_odlua'.tr(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _benefit('📍', 'bo_benefit_neighbours'.tr()),
                _benefit('🧾', 'bo_benefit_orders'.tr()),
                _benefit('🔖', 'bo_benefit_qr'.tr()),
                const SizedBox(height: 14),
                Text(
                  'bo_what_do_you_sell'.tr(),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text),
                ),
                const SizedBox(height: 10),
                _pillarCard(
                  title: 'tab_taste'.tr(),
                  subtitle: 'bo_taste_sub'.tr(),
                  color: BoColors.tasteTint,
                  border: BoColors.tasteBorder,
                  onTap: () => onPick(BusinessPillar.taste),
                  context: context,
                ),
                const SizedBox(height: 10),
                _pillarCard(
                  title: 'tab_discover'.tr(),
                  subtitle: 'bo_discover_sub'.tr(),
                  color: BoColors.discTint,
                  border: BoColors.discBorder,
                  onTap: () => onPick(BusinessPillar.discover),
                  context: context,
                ),
                const SizedBox(height: 14),
                Center(
                  child: Text(
                    'bo_takes_5_min'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: BoColors.muted),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _benefit(String emoji, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 16)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text,
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w600, color: BoColors.text)),
            ),
          ],
        ),
      );

  Widget _pillarCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required Color color,
    required Color border,
    required VoidCallback onTap,
  }) {
    final rtl = Directionality.of(context) == ui.TextDirection.rtl;
    return BoCard(
      color: color,
      borderColor: border,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 12, color: BoColors.muted)),
              ],
            ),
          ),
          Icon(rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
              color: BoColors.text),
        ],
      ),
    );
  }
}

/// Exposed for other screens (e.g. reopen flow after rejection).
Future<void> resetBusinessApplicationToDraft() async {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return;
  await FirebaseFirestore.instance
      .collection('business_applications')
      .doc(uid)
      .set({'status': BusinessAppStatus.draft}, SetOptions(merge: true));
}
