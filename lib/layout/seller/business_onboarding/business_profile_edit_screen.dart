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
import 'package:odlua/layout/taste/taste_models.dart' show bizKey;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:video_player/video_player.dart';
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

  // Personal page (seller-profile template).
  final _personName = TextEditingController();
  final _roots = TextEditingController();
  final _quote = TextEditingController();
  final _specialNote = TextEditingController();
  final _signatureStory = TextEditingController();
  final _company = TextEditingController();
  final _legalAddress = TextEditingController();
  final _captions = List.generate(3, (_) => TextEditingController());
  final _socials = {
    'instagram': TextEditingController(),
    'facebook': TextEditingController(),
    'tiktok': TextEditingController(),
    'website': TextEditingController(),
  };
  String _pillar = 'taste';
  SpTint get _tint => SpTint.of(_pillar);
  final List<String> _photos = ['', '', ''];
  String _specialDay = '';
  String _voiceUrl = '';
  int _voiceSeconds = 0;
  String _signatureDishId = '';
  List<String> _languages = [];
  List<String> _extraLanguages = [];
  List<(String, String)> _dishes = [];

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
    for (final c in [
      _name, _bio, _radius, _fee, _minOrder, _prep, _publicPhone,
      _personName, _roots, _quote,
      _specialNote, _signatureStory, _company, _legalAddress,
      ..._captions, ..._socials.values,
    ]) {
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

      String s(String k) => (d[k] ?? '').toString();
      _pillar = s('businessPillar').isNotEmpty ? s('businessPillar') : 'taste';
      _personName.text = s('personName');
      _roots.text = s('roots');
      _quote.text = s('quote');
      _specialDay = s('specialDay');
      _specialNote.text = s('specialNote');
      _voiceUrl = s('voiceUrl');
      _voiceSeconds = (d['voiceSeconds'] is num) ? (d['voiceSeconds'] as num).toInt() : 0;
      _signatureDishId = s('signatureDishId');
      _signatureStory.text = s('signatureStory');
      _company.text = s('legalCompany');
      _legalAddress.text = s('legalAddress');
      final rawLangs = _strList(d['spokenLanguages']).isNotEmpty
          ? _strList(d['spokenLanguages'])
          : _strList(d['languages']);
      _languages = [];
      _extraLanguages = [];
      for (final raw in rawLangs) {
        final v = raw.trim();
        final vl = v.toLowerCase();
        String? matched;
        if (kSellerLanguages.containsKey(vl)) {
          matched = vl;
        } else {
          for (final entry in kSellerLanguages.entries) {
            if (entry.value.toLowerCase() == vl) {
              matched = entry.key;
              break;
            }
          }
        }
        if (matched == null) {
          const aliases = {
            'arabic': 'ar', 'arabisch': 'ar', 'arabe': 'ar',
            'german': 'de', 'allemand': 'de', 'ألمانية': 'de',
            'english': 'en', 'englisch': 'en', 'anglais': 'en', 'إنجليزية': 'en',
            'french': 'fr', 'französisch': 'fr', 'francais': 'fr', 'فرنسية': 'fr',
            'turkish': 'tr', 'türkisch': 'tr', 'turc': 'tr',
            'spanish': 'es', 'spanisch': 'es', 'espagnol': 'es',
            'italian': 'it', 'italienisch': 'it', 'italien': 'it',
          };
          matched = aliases[vl];
        }
        if (matched != null) {
          if (!_languages.contains(matched)) _languages.add(matched);
        } else if (v.isNotEmpty && !_extraLanguages.contains(v)) {
          _extraLanguages.add(v);
        }
      }
      final kp = d['kitchenPhotos'];
      if (kp is List) {
        for (var i = 0; i < kp.length && i < 3; i++) {
          final e = kp[i];
          if (e is Map) {
            _photos[i] = (e['url'] ?? '').toString();
            _captions[i].text = (e['caption'] ?? '').toString();
          }
        }
      }
      final so = d['socialLinks'];
      if (so is Map) {
        _socials.forEach((k, c) => c.text = (so[k] ?? '').toString());
      }
      try {
        final ds = await _db.collection('dishes').where('chefID', isEqualTo: _uid).get();
        _dishes = ds.docs
            .map((x) => (x.id, (x.data()['name'] ?? '').toString()))
            .where((x) => x.$2.isNotEmpty)
            .toList();
      } catch (_) {}
      if (_signatureDishId.isNotEmpty && !_dishes.any((x) => x.$1 == _signatureDishId)) {
        _signatureDishId = '';
      }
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
        if (field == 'image') 'photoURL': url,
        if (field == 'image') 'portrait': url,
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

  Future<void> _removeCover() async {
    setState(() => _uploading = 'cover');
    try {
      await _db.collection('users').doc(_uid).set({
        'cover': '',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (mounted) setState(() => _cover = '');
    } catch (e) {
      DebugHelper.logError('Remove cover failed: $e');
      if (mounted) boSnack(context, 'bo_err_upload'.tr());
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  /// Uploads a picked image to business_media and returns its URL
  /// (saved to the profile with the rest on "Save").
  Future<String?> _pickAndUpload(String key) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200, imageQuality: 85);
    if (x == null) return null;
    setState(() => _uploading = key);
    try {
      final bytes = await x.readAsBytes();
      final ref = FirebaseStorage.instance
          .ref()
          .child('business_media')
          .child(_uid)
          .child('${key}_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      return await ref.getDownloadURL();
    } catch (e) {
      DebugHelper.logError('Upload $key failed: $e');
      if (mounted) boSnack(context, 'bo_err_upload'.tr());
      return null;
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Future<void> _pickVoice() async {
    final r = await FilePicker.pickFiles(type: FileType.audio, withData: true);
    final f = r?.files.single;
    final bytes = f?.bytes;
    if (f == null || bytes == null) return;
    if (bytes.length > 15 * 1024 * 1024) {
      if (mounted) boSnack(context, 'bo_err_upload'.tr());
      return;
    }
    setState(() => _uploading = 'voice');
    try {
      final ext = (f.extension ?? 'm4a').toLowerCase();
      final ref = FirebaseStorage.instance
          .ref()
          .child('business_media')
          .child(_uid)
          .child('voice_${DateTime.now().millisecondsSinceEpoch}.$ext');
      await ref.putData(bytes, SettableMetadata(contentType: ext == 'mp3' ? 'audio/mpeg' : 'audio/$ext'));
      final url = await ref.getDownloadURL();
      var secs = 0;
      try {
        final c = VideoPlayerController.networkUrl(Uri.parse(url));
        await c.initialize();
        secs = c.value.duration.inSeconds;
        await c.dispose();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _voiceUrl = url;
          _voiceSeconds = secs;
        });
        boSnack(context, 'slr_edit_voice_set'.tr(), error: false);
      }
    } catch (e) {
      DebugHelper.logError('Upload voice failed: $e');
      if (mounted) boSnack(context, 'bo_err_upload'.tr());
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Map<String, dynamic> _personalFields() {
    final photos = <Map<String, String>>[
      for (var i = 0; i < 3; i++)
        if (_photos[i].isNotEmpty) {'url': _photos[i], 'caption': _captions[i].text.trim()},
    ];
    final socials = <String, String>{
      for (final e in _socials.entries)
        if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
    };
    return {
      'personName': _personName.text.trim(),
      'roots': _roots.text.trim(),
      'quote': _quote.text.trim(),
      'kitchenPhotos': photos,
      if (_pillar != 'discover') ...{
        'specialDay': _openDays.contains(_specialDay) ? _specialDay : '',
        'specialNote': _specialNote.text.trim(),
      },
      'voiceUrl': _voiceUrl,
      'voiceSeconds': _voiceSeconds,
      'signatureDishId': _signatureDishId,
      'signatureStory': _signatureStory.text.trim(),
      'spokenLanguages': [..._languages, ..._extraLanguages],
      'socialLinks': socials,
      'legalCompany': _company.text.trim(),
      'legalAddress': _legalAddress.text.trim(),
    };
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final needCuisine = _pillar != 'discover';
    if (name.isEmpty || (!_pickup && !_delivery) || _openDays.isEmpty || (needCuisine && _cuisines.isEmpty)) {
      boSnack(context, 'bo_err_fill_required'.tr());
      return;
    }
    setState(() => _saving = true);
    try {
      await _db.collection('users').doc(_uid).set({
        'businessName': name,
        'chefName': name,
        // One identity: the account is shown under the business name.
        'name': name,
        'displayName': name,
        'bio': _bio.text.trim(),
        'publicPhone': _publicPhone.text.trim(),
        if (_address != null) 'pickupAddress': _address!.toFirestore(),
        if (needCuisine && _cuisines.isNotEmpty) ...{
          'cuisines': _cuisines,
          'cuisine': _cuisines.first,
        },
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
        ..._personalFields(),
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
      backgroundColor: SpColors.paper,
      body: Column(
          children: [
            _editHeader(),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: BoColors.green))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                      children: [
                        _mediaCard(),
                        const SizedBox(height: 12),
                        _textCard('bo_business_name'.tr(), _name, maxLength: 60),
                        const SizedBox(height: 12),
                        _textCard(bizKey('bo_check_about', _pillar == 'discover').tr(), _bio,
                            maxLines: 4, maxLength: 400, hint: 'bo_about_hint'.tr()),
                        const SizedBox(height: 12),
                        _phoneCard(),
                        const SizedBox(height: 12),
                        _addressCard(),
                        if (_pillar != 'discover') ...[
                          const SizedBox(height: 12),
                          _cuisineCard(),
                        ],
                        const SizedBox(height: 12),
                        _workCard(),
                        const SizedBox(height: 12),
                        _hoursCard(),
                        const SizedBox(height: 12),
                        _paymentsCard(),
                        ..._personalSection(),
                      ],
                    ),
            ),
            Container(
              decoration: const BoxDecoration(
                color: SpColors.paper,
                border: Border(top: BorderSide(color: SpColors.line)),
              ),
              padding: EdgeInsets.fromLTRB(20, 10, 20, 10 + MediaQuery.of(context).padding.bottom),
              child: BoPrimaryButton(
                label: 'save'.tr(),
                loading: _saving,
                onPressed: _loading || _saving ? null : _save,
              ),
            ),
          ],
        ),
    );
  }

  /// Category-tinted header with blob, close button and title (odlua.com style).
  Widget _editHeader() {
    final t = _tint;
    return Container(
      color: t.bg,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          PositionedDirectional(
            end: -70,
            top: -40,
            child: Transform.rotate(
              angle: 0.14,
              child: ClipPath(
                clipper: const OShapeClipper(),
                child: Container(width: 200, height: 170, color: t.shape),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: Row(
                children: [
                  BoCircleButton(icon: Icons.close_rounded, onTap: () => Navigator.pop(context)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsetsDirectional.only(end: 6),
                            decoration: BoxDecoration(color: t.dot, shape: BoxShape.circle),
                          ),
                          Text(
                            switch (_pillar) {
                              'discover' => 'tab_discover'.tr(),
                              'share' => 'hub_share'.tr(),
                              _ => 'tab_taste'.tr(),
                            },
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .4, color: SpColors.green),
                          ),
                        ]),
                        const SizedBox(height: 2),
                        Text('bo_edit_profile'.tr(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: SpColors.green)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsetsDirectional.only(end: 6),
            decoration: const BoxDecoration(color: SpColors.saffron, shape: BoxShape.circle),
          ),
          Flexible(
            child: Text(t,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: SpColors.green)),
          ),
        ]),
      );

  Widget _mediaCard() {
    return BoCard(
      child: Row(
        children: [
          GestureDetector(
            onTap: _uploading == null ? () => _uploadImage('image') : null,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 6, top: 10),
                  child: OPortrait(
                    width: 78,
                    height: 88,
                    border: 3,
                    tint: _tint,
                    child: Container(
                      color: _tint.shape,
                      alignment: Alignment.center,
                      child: _uploading == 'image'
                          ? const CircularProgressIndicator(color: BoColors.green)
                          : (_image.isNotEmpty
                              ? Image.network(_image, cacheWidth: 400, fit: BoxFit.cover, width: 78, height: 88)
                              : const Icon(Icons.add_a_photo_outlined, color: BoColors.green)),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text('bo_check_logo'.tr(),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: SpColors.text2)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  onTap: _uploading == null ? () => _uploadImage('cover') : null,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      height: 96,
                      width: double.infinity,
                      color: _tint.bg,
                      child: _uploading == 'cover'
                          ? const Center(child: CircularProgressIndicator(color: BoColors.green))
                          : (_cover.isNotEmpty
                              ? Image.network(_cover, cacheWidth: 600, fit: BoxFit.cover)
                              : Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    PositionedDirectional(
                                      start: -24,
                                      top: 18,
                                      child: Container(
                                        width: 96,
                                        height: 90,
                                        decoration: BoxDecoration(
                                          color: _tint.shape,
                                          borderRadius: const BorderRadius.all(Radius.elliptical(48, 45)),
                                        ),
                                      ),
                                    ),
                                    Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.add_photo_alternate_outlined, color: BoColors.green, size: 22),
                                          const SizedBox(height: 2),
                                          Text('bo_cover_brand_hint'.tr(),
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                  fontSize: 10.5, fontWeight: FontWeight.w700, color: BoColors.green)),
                                        ],
                                      ),
                                    ),
                                  ],
                                )),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text('bo_check_cover'.tr(),
                          style: const TextStyle(fontSize: 11.5, color: BoColors.muted)),
                    ),
                    if (_cover.isNotEmpty && _uploading == null)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _removeCover,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                          child: Text('bo_cover_use_brand'.tr(),
                              style: const TextStyle(
                                  fontSize: 11.5, fontWeight: FontWeight.w700, color: BoColors.green)),
                        ),
                      ),
                  ],
                ),
              ],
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

  // ── Personal page ──────────────────────────────────────────
  Widget _field(TextEditingController c, String hint, {int maxLines = 1, int? maxLength, TextInputType? type}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: TextField(
        controller: c,
        maxLines: maxLines,
        minLines: 1,
        maxLength: maxLength,
        keyboardType: type,
        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: BoColors.text),
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 13.5, color: BoColors.muted, fontWeight: FontWeight.w400),
          counterText: '',
        ),
      ),
    );
  }

  Widget _photoBox(String url, String key, VoidCallback onTap, {double w = 86, double h = 96}) {
    return GestureDetector(
      onTap: _uploading == null ? onTap : null,
      child: SizedBox(
        width: w,
        height: h,
        child: ClipPath(
          clipper: const OShapeClipper(),
          child: Container(
            color: _tint.shape,
            alignment: Alignment.center,
            child: _uploading == key
                ? const CircularProgressIndicator(color: BoColors.green)
                : (url.isNotEmpty
                    ? Image.network(url, cacheWidth: 600, fit: BoxFit.cover, width: w, height: h)
                    : const Icon(Icons.add_a_photo_outlined, color: BoColors.green)),
          ),
        ),
      ),
    );
  }

  List<Widget> _personalSection() {
    const gap = SizedBox(height: 12);
    return [
      const SizedBox(height: 22),
      Text('slr_edit_personal'.tr(),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: SpColors.green)),
      const SizedBox(height: 4),
      Text('slr_edit_personal_sub'.tr(), style: const TextStyle(fontSize: 13, height: 1.4, color: SpColors.text2)),
      gap,
      // Name + quote
      BoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _field(_personName, 'slr_edit_person'.tr(), maxLength: 30),
          const SizedBox(height: 6),
          _field(_quote, 'slr_edit_quote'.tr(), maxLines: 3, maxLength: 160),
        ]),
      ),
      gap,
      BoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('slr_edit_photos'.tr()),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(end: i < 2 ? 8 : 0),
                    child: Column(children: [
                      _photoBox(_photos[i], 'kitchen$i', () async {
                        final u = await _pickAndUpload('kitchen$i');
                        if (u != null && mounted) setState(() => _photos[i] = u);
                      }),
                      if (_photos[i].isNotEmpty)
                        TextButton(
                          onPressed: () => setState(() => _photos[i] = ''),
                          child: Text('slr_edit_remove'.tr(), style: const TextStyle(fontSize: 11)),
                        ),
                      _field(_captions[i], 'slr_edit_caption'.tr(), maxLength: 30),
                    ]),
                  ),
                ),
            ],
          ),
        ]),
      ),
      if (_pillar != 'discover') ...[
        gap,
        BoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _label('slr_edit_special'.tr()),
            Wrap(spacing: 8, runSpacing: 8, children: [
              BoChip(
                label: 'slr_edit_special_none'.tr(),
                selected: !_openDays.contains(_specialDay),
                onTap: () => setState(() => _specialDay = ''),
              ),
              for (final d in _days.where(_openDays.contains))
                BoChip(
                  label: 'bo_day_${d.toLowerCase()}'.tr(),
                  selected: _specialDay == d,
                  onTap: () => setState(() => _specialDay = d),
                ),
            ]),
            const SizedBox(height: 8),
            _field(_specialNote, 'slr_edit_special_note'.tr(), maxLines: 2, maxLength: 120),
          ]),
        ),
      ],
      gap,
      BoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('slr_edit_voice'.tr()),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _uploading == null ? _pickVoice : null,
                icon: _uploading == 'voice'
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(_voiceUrl.isEmpty ? Icons.mic_none_rounded : Icons.check_circle_outline_rounded),
                label: Text(_voiceUrl.isEmpty
                    ? 'slr_edit_voice_pick'.tr()
                    : '${'slr_edit_voice_set'.tr()}${_voiceSeconds > 0 ? ' · ${_voiceSeconds}s' : ''}'),
              ),
            ),
            if (_voiceUrl.isNotEmpty)
              TextButton(
                onPressed: () => setState(() {
                  _voiceUrl = '';
                  _voiceSeconds = 0;
                }),
                child: Text('slr_edit_remove'.tr()),
              ),
          ]),
        ]),
      ),
      if (_pillar != 'discover') ...[
      gap,
      BoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('slr_edit_signature'.tr()),
          DropdownButton<String>(
            isExpanded: true,
            value: _signatureDishId,
            underline: const SizedBox.shrink(),
            items: [
              DropdownMenuItem(value: '', child: Text('slr_edit_signature_auto'.tr())),
              for (final d in _dishes) DropdownMenuItem(value: d.$1, child: Text(d.$2, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _signatureDishId = v ?? ''),
          ),
          _field(_signatureStory, 'slr_edit_signature_story'.tr(), maxLines: 3, maxLength: 240),
        ]),
      ),
      ],
      gap,
      BoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('slr_edit_languages'.tr()),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: kSellerLanguages.entries.map((e) {
              final sel = _languages.contains(e.key);
              return BoChip(
                label: e.value,
                selected: sel,
                onTap: () => setState(() => sel ? _languages.remove(e.key) : _languages.add(e.key)),
              );
            }).toList(),
          ),
        ]),
      ),
      gap,
      BoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('slr_edit_socials'.tr()),
          _field(_socials['instagram']!, 'Instagram (@…)', type: TextInputType.url),
          _field(_socials['facebook']!, 'Facebook', type: TextInputType.url),
          _field(_socials['tiktok']!, 'TikTok (@…)', type: TextInputType.url),
          _field(_socials['website']!, 'slr_website'.tr(), type: TextInputType.url),
        ]),
      ),
      gap,
      BoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('slr_edit_legal'.tr()),
          _field(_company, 'slr_edit_company'.tr(), maxLength: 80),
          _field(_legalAddress, 'slr_edit_legal_address'.tr(), maxLines: 2, maxLength: 160),
        ]),
      ),
    ];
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
