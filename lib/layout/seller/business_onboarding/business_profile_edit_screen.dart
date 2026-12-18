// ─────────────────────────────────────────
// Screen: BusinessProfileEditScreen
// Description: Lets an APPROVED seller edit their public business profile
//   (logo, cover, name, about, address, cuisines, pickup/delivery, hours,
//   payments, prep time). Writes directly to users/{uid} (owner-writable).
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/location/widgets/location_selector_widget.dart';
import 'package:odlua/utils/models/structured_address_model.dart';

class BusinessProfileEditScreen extends StatefulWidget {
  const BusinessProfileEditScreen({super.key});

  @override
  State<BusinessProfileEditScreen> createState() => _BusinessProfileEditScreenState();
}

class _BusinessProfileEditScreenState extends State<BusinessProfileEditScreen> {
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

  final _db = FirebaseFirestore.instance;
  String get _uid => FirebaseAuth.instance.currentUser!.uid;

  final _name = TextEditingController();
  final _bio = TextEditingController();
  final _radius = TextEditingController();
  final _fee = TextEditingController();
  final _minOrder = TextEditingController();
  final _prep = TextEditingController();
  final _publicPhone = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _uploading; // 'image' | 'cover'
  String _image = '';
  String _cover = '';
  StructuredAddress? _address;
  List<String> _cuisines = [];
  bool _pickup = true;
  bool _delivery = false;
  List<String> _openDays = [];
  String _openFrom = '10:00';
  String _openTo = '20:00';
  List<String> _payments = ['cash'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _bio, _radius, _fee, _minOrder, _prep, _publicPhone]) {
      c.dispose();
    }
    super.dispose();
  }

  String _num(dynamic v, String fallback) {
    if (v is num) return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    return fallback;
  }

  List<String> _strList(dynamic v) =>
      v is List ? v.map((e) => e.toString()).where((e) => e.isNotEmpty).toList() : <String>[];

  Future<void> _load() async {
    try {
      final d = (await _db.collection('users').doc(_uid).get()).data() ?? {};
      _name.text = (d['businessName'] ?? d['chefName'] ?? '').toString();
      _bio.text = (d['bio'] ?? '').toString();
      _publicPhone.text = (d['publicPhone'] ?? '').toString();
      _image = (d['image'] ?? d['profileImage'] ?? '').toString();
      _cover = (d['cover'] ?? '').toString();
      final addr = d['pickupAddress'];
      if (addr is Map) {
        try {
          _address = StructuredAddress.fromFirestore(Map<String, dynamic>.from(addr));
        } catch (_) {}
      }
      _cuisines = _strList(d['cuisines']);
      if (_cuisines.isEmpty && d['cuisine'] != null) _cuisines = [d['cuisine'].toString()];
      _pickup = d['offersPickup'] != false;
      _delivery = d['offersDelivery'] == true;
      _radius.text = _num(d['deliveryRadiusKm'], '3');
      _fee.text = _num(d['deliveryFee'], '0');
      _minOrder.text = _num(d['minOrder'], '0');
      _prep.text = _num(d['prepMinutes'], '20');
      _openDays = _strList(d['openDays']);
      _openFrom = (d['openFrom'] ?? '10:00').toString();
      _openTo = (d['openTo'] ?? '20:00').toString();
      final p = _strList(d['acceptedPayments']);
      if (p.isNotEmpty) _payments = p;
    } catch (e) {
      DebugHelper.logError('Load business profile failed: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  double _parse(TextEditingController c, double fallback) =>
      double.tryParse(c.text.trim().replaceAll(',', '.')) ?? fallback;

  Future<void> _uploadImage(String field) async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: field == 'cover' ? 1800 : 800,
      imageQuality: 85,
    );
    if (x == null) return;
    setState(() => _uploading = field);
    try {
      final bytes = await x.readAsBytes();
      final ref = FirebaseStorage.instance
          .ref()
          .child('business_media')
          .child(_uid)
          .child('${field}_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      final url = await ref.getDownloadURL();
      await _db.collection('users').doc(_uid).set({
        field: url,
        if (field == 'image') 'profileImage': url,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (mounted) setState(() => field == 'cover' ? _cover = url : _image = url);
    } catch (e) {
      DebugHelper.logError('Upload $field failed: $e');
      if (mounted) boSnack(context, 'bo_err_upload'.tr());
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || (!_pickup && !_delivery) || _openDays.isEmpty || _cuisines.isEmpty) {
      boSnack(context, 'bo_err_fill_required'.tr());
      return;
    }
    setState(() => _saving = true);
    try {
      await _db.collection('users').doc(_uid).set({
        'businessName': name,
        'chefName': name,
        'bio': _bio.text.trim(),
        'publicPhone': _publicPhone.text.trim(),
        if (_address != null) 'pickupAddress': _address!.toFirestore(),
        'cuisines': _cuisines,
        'cuisine': _cuisines.first,
        'offersPickup': _pickup,
        'offersDelivery': _delivery,
        'deliveryRadiusKm': _parse(_radius, 3),
        'deliveryFee': _parse(_fee, 0),
        'minOrder': _parse(_minOrder, 0),
        'prepMinutes': _parse(_prep, 20).round().clamp(5, 240),
        'openDays': _openDays,
        'openFrom': _openFrom,
        'openTo': _openTo,
        'operatingSchedule': _openDays.join(', '),
        'acceptedPayments': _payments,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!mounted) return;
      try {
        OdluaCubit.get(context).getUserData();
      } catch (_) {}
      boSnack(context, 'bo_profile_saved'.tr(), error: false);
      Navigator.pop(context, true);
    } catch (e) {
      DebugHelper.logError('Save business profile failed: $e');
      if (mounted) boSnack(context, 'bo_err_send'.tr());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickTime(bool from) async {
    final s = from ? _openFrom : _openTo;
    final p = s.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(p[0]) ?? 12,
        minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0,
      ),
    );
    if (t == null) return;
    final v = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    setState(() => from ? _openFrom = v : _openTo = v);
  }

  // ── UI ─────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  BoCircleButton(icon: Icons.close_rounded, onTap: () => Navigator.pop(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('bo_edit_profile'.tr(),
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800, color: BoColors.text)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: BoColors.green))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      children: [
                        _mediaCard(),
                        const SizedBox(height: 10),
                        _textCard('bo_business_name'.tr(), _name, maxLength: 60),
                        const SizedBox(height: 10),
                        _textCard('bo_check_about'.tr(), _bio,
                            maxLines: 4, maxLength: 400, hint: 'bo_about_hint'.tr()),
                        const SizedBox(height: 10),
                        _phoneCard(),
                        const SizedBox(height: 10),
                        _addressCard(),
                        const SizedBox(height: 10),
                        _cuisineCard(),
                        const SizedBox(height: 10),
                        _workCard(),
                        const SizedBox(height: 10),
                        _hoursCard(),
                        const SizedBox(height: 10),
                        _paymentsCard(),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: BoPrimaryButton(
                label: 'save'.tr(),
                loading: _saving,
                onPressed: _loading || _saving ? null : _save,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 11.5, color: BoColors.muted)),
      );

  Widget _mediaCard() {
    return BoCard(
      child: Row(
        children: [
          GestureDetector(
            onTap: _uploading == null ? () => _uploadImage('image') : null,
            child: Column(
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: BoColors.tasteTint,
                  backgroundImage: _image.isNotEmpty ? NetworkImage(_image) : null,
                  child: _uploading == 'image'
                      ? const CircularProgressIndicator(color: BoColors.green)
                      : (_image.isEmpty
                          ? const Icon(Icons.add_a_photo_outlined, color: BoColors.green)
                          : null),
                ),
                const SizedBox(height: 6),
                Text('bo_check_logo'.tr(),
                    style: const TextStyle(fontSize: 11.5, color: BoColors.muted)),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: GestureDetector(
              onTap: _uploading == null ? () => _uploadImage('cover') : null,
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      height: 68,
                      width: double.infinity,
                      color: BoColors.tasteTint,
                      child: _uploading == 'cover'
                          ? const Center(child: CircularProgressIndicator(color: BoColors.green))
                          : (_cover.isNotEmpty
                              ? Image.network(_cover, fit: BoxFit.cover)
                              : const Icon(Icons.add_photo_alternate_outlined,
                                  color: BoColors.green)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('bo_check_cover'.tr(),
                      style: const TextStyle(fontSize: 11.5, color: BoColors.muted)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _textCard(String label, TextEditingController c,
      {int maxLines = 1, int? maxLength, String? hint}) {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(label),
          TextField(
            controller: c,
            maxLines: maxLines,
            maxLength: maxLength,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: BoColors.text),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: hint,
              counterText: maxLines > 1 ? null : '',
            ),
          ),
        ],
      ),
    );
  }

  Widget _phoneCard() {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('bo_public_phone'.tr()),
          TextField(
            controller: _publicPhone,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))],
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: BoColors.text),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: '+49 170 …',
            ),
          ),
          Text('bo_public_phone_hint'.tr(),
              style: const TextStyle(fontSize: 11, color: BoColors.muted)),
        ],
      ),
    );
  }

  Widget _addressCard() {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('bo_address'.tr()),
          LocationSelectorWidget(
            initialAddress: _address,
            onAddressComplete: (a) => setState(() => _address = a),
          ),
        ],
      ),
    );
  }

  Widget _cuisineCard() {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('bo_your_cuisine'.tr()),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _regions.map((r) {
              final sel = _cuisines.contains(r);
              return BoChip(
                label: r.tr(),
                selected: sel,
                onTap: () => setState(() {
                  if (sel) {
                    if (_cuisines.length > 1) _cuisines.remove(r);
                  } else {
                    _cuisines.add(r);
                  }
                }),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _numField(String label, TextEditingController c, String suffix) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: BoColors.muted)),
          TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text),
            decoration: InputDecoration(isDense: true, suffixText: suffix),
          ),
        ],
      ),
    );
  }

  Widget _switchRow(String title, String sub, bool value, ValueChanged<bool> onChanged) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w700, color: BoColors.text)),
              Text(sub, style: const TextStyle(fontSize: 11.5, color: BoColors.muted)),
            ],
          ),
        ),
        Switch(value: value, activeThumbColor: BoColors.green, onChanged: onChanged),
      ],
    );
  }

  Widget _workCard() {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _switchRow('bo_pickup'.tr(), 'bo_pickup_sub'.tr(), _pickup,
              (v) => setState(() => _pickup = v)),
          const Divider(height: 20, color: BoColors.border),
          _switchRow('bo_delivery'.tr(), 'bo_delivery_sub'.tr(), _delivery,
              (v) => setState(() => _delivery = v)),
          if (_delivery) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                _numField('bo_delivery_radius'.tr(), _radius, 'km'),
                const SizedBox(width: 10),
                _numField('bo_delivery_fee'.tr(), _fee, '€'),
                const SizedBox(width: 10),
                _numField('bo_min_order_label'.tr(), _minOrder, '€'),
              ],
            ),
          ],
          const Divider(height: 24, color: BoColors.border),
          Row(children: [_numField('bo_prep_time'.tr(), _prep, 'min'), const Spacer()]),
        ],
      ),
    );
  }

  Widget _hoursCard() {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('bo_opening_hours'.tr()),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _days.map((d) {
              final sel = _openDays.contains(d);
              return BoChip(
                label: 'bo_day_${d.toLowerCase()}'.tr(),
                selected: sel,
                onTap: () => setState(() {
                  if (sel) {
                    _openDays.remove(d);
                  } else {
                    _openDays = _days.where((x) => x == d || _openDays.contains(x)).toList();
                  }
                }),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _pickTime(true),
                  child: Text('${'bo_from'.tr()} $_openFrom'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _pickTime(false),
                  child: Text('${'bo_to'.tr()} $_openTo'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _paymentsCard() {
    Widget chip(String key, String label) {
      final sel = _payments.contains(key);
      return BoChip(
        label: label,
        selected: sel,
        onTap: () => setState(() {
          if (sel) {
            if (_payments.length > 1) _payments.remove(key);
          } else {
            _payments.add(key);
          }
        }),
      );
    }

    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('bo_payments'.tr()),
          Wrap(spacing: 8, runSpacing: 8, children: [
            chip('cash', 'bo_pay_cash'.tr()),
            chip('card', 'bo_pay_card'.tr()),
          ]),
        ],
      ),
    );
  }
}
