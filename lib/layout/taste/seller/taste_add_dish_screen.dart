// â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
// Screen: Add / edit a dish (Taste seller). Photos, name, price, unit,
// menu section, allergens (required) and optional details.
// Writes `dishes` docs compatible with the rest of the app.
// â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/dish_sheet.dart';
import 'package:odlua/layout/taste/kitchen_page.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';

const kSoldAsUnits = ['portion', 'piece', 'box', 'kg', 'jar'];

class TasteAddDishScreen extends StatefulWidget {
  final TasteKitchen kitchen;
  final TasteDish? dish;
  final String? initialSection;
  const TasteAddDishScreen({super.key, required this.kitchen, this.dish, this.initialSection});

  @override
  State<TasteAddDishScreen> createState() => _TasteAddDishScreenState();
}

class _TasteAddDishScreenState extends State<TasteAddDishScreen> {
  late final _name = TextEditingController(text: widget.dish?.name ?? '');
  late final _price = TextEditingController(
      text: widget.dish == null ? '' : widget.dish!.price.toStringAsFixed(2));
  late final _desc = TextEditingController(text: widget.dish?.description ?? '');
  late final _portion = TextEditingController(text: widget.dish?.portionInfo ?? '');
  final _photos = <XFile>[];
  late final List<String> _existing = List.of(widget.dish?.images ?? const []);
  late String _soldAs = widget.dish?.soldAs ?? 'portion';
  late String _section;
  late Set<String> _allergens = {...?widget.dish?.allergens};
  late bool _allergensSet = widget.dish != null;
  late final Map<String, bool> _diet = {
    'halal': widget.dish?.diet['halal'] == true,
    'vegan': widget.dish?.diet['vegan'] == true,
    'vegetarian': widget.dish?.diet['vegetarian'] == true,
  };
  late final List<DishOption> _sizes = List.of(widget.dish?.sizes ?? const []);
  late bool _popular = widget.dish?.popular ?? false;
  bool _more = false;
  bool _saving = false;

  List<String> get _sections => widget.kitchen.isBakery ? kBakerySections : kRestaurantSections;

  @override
  void initState() {
    super.initState();
    _section = widget.dish?.section ?? widget.initialSection ?? _sections[widget.kitchen.isBakery ? 0 : 1];
    _more = (widget.dish?.description.isNotEmpty ?? false) || (widget.dish?.sizes.isNotEmpty ?? false);
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _desc.dispose();
    _portion.dispose();
    super.dispose();
  }

  Future<void> _addPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: BoColors.card,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text('ts_camera'.tr()),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text('ts_gallery'.tr()),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (source == null) return;
    final img = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 82);
    if (img != null && mounted) setState(() => _photos.add(img));
  }

  Future<List<String>> _upload() async {
    final urls = <String>[];
    for (final p in _photos) {
      final bytes = await p.readAsBytes();
      final name = '${DateTime.now().millisecondsSinceEpoch}_${p.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}';
      final ref = FirebaseStorage.instance.ref().child('dishes').child(name);
      final type = p.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
      await ref.putData(bytes, SettableMetadata(contentType: type));
      urls.add(await ref.getDownloadURL());
    }
    return urls;
  }

  Future<void> _pickAllergens() async {
    final picked = <String>{..._allergens};
    final r = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BoColors.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('select_allergens'.tr(),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: BoColors.text)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in kAllergenKeys)
                      BoChip(
                        label: allergenLabel(a),
                        selected: picked.contains(a),
                        showCheck: true,
                        onTap: () => setS(() => picked.contains(a) ? picked.remove(a) : picked.add(a)),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                BoPrimaryButton(label: 'save'.tr(), onPressed: () => Navigator.pop(ctx, picked)),
              ],
            ),
          ),
        ),
      ),
    );
    if (r != null) {
      setState(() {
        _allergens = r;
        _allergensSet = true;
      });
    }
  }

  Future<void> _addSize() async {
    final label = TextEditingController();
    final extra = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: BoColors.card,
        title: Text('ts_add_size'.tr()),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: label, decoration: InputDecoration(labelText: 'ts_size_name'.tr())),
          TextField(
            controller: extra,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'ts_size_extra'.tr(), prefixText: '+â‚¬ '),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('save'.tr())),
        ],
      ),
    );
    if (ok == true && label.text.trim().isNotEmpty) {
      setState(() => _sizes.add(DishOption(
          label.text.trim(), double.tryParse(extra.text.replaceAll(',', '.')) ?? 0)));
    }
  }

  Future<void> _save() async {
    final price = double.tryParse(_price.text.trim().replaceAll(',', '.'));
    if (_name.text.trim().isEmpty) return boSnack(context, 'ts_err_name'.tr());
    if (price == null || price <= 0) return boSnack(context, 'ts_err_price'.tr());
    if (_photos.isEmpty && _existing.isEmpty) return boSnack(context, 'images_required'.tr());
    if (!_allergensSet) return boSnack(context, 'allergens_required_warning'.tr());
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    setState(() => _saving = true);
    try {
      final urls = [..._existing, ...await _upload()];
      final k = widget.kitchen;
      final data = <String, dynamic>{
        'chefID': uid,
        'chefName': k.name,
        'name': _name.text.trim(),
        'description': _desc.text.trim(),
        'imageURLs': urls,
        'price': price,
        'currency': 'EUR',
        'isSharing': false,
        'availabilityType': 'sell',
        'category': _section,
        'cuisine': k.cuisines.isNotEmpty ? k.cuisines.first : '',
        'soldAs': _soldAs,
        'businessType': k.businessType,
        'allergies': {for (final a in kAllergenKeys) a: _allergens.contains(a)},
        'dietaryOptions': _diet,
        'sizes': _sizes.map((s) => s.toMap()).toList(),
        'portionInfo': _portion.text.trim(),
        'popular': _popular,
        'preparationTimeMins': k.prepMinutes,
        'pickupAvailable': k.offersPickup,
        'deliveryAvailable': k.offersDelivery,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      final a = k.address;
      if (a != null) {
        data['exactLocation'] = a;
        if ((a['city'] ?? '').toString().isNotEmpty) data['city'] = a['city'];
        if ((a['postalCode'] ?? '').toString().isNotEmpty) data['postalCode'] = a['postalCode'];
        if ((a['country'] ?? '').toString().isNotEmpty) data['country'] = a['country'];
        if ((a['countryCode'] ?? '').toString().isNotEmpty) data['countryCode'] = a['countryCode'];
      }
      if (k.lat != null && k.lng != null && !(k.lat == 0 && k.lng == 0)) {
        data['lat'] = k.lat;
        data['lng'] = k.lng;
        data['geo'] = GeoPoint(k.lat!, k.lng!);
      }
      final col = FirebaseFirestore.instance.collection('dishes');
      if (widget.dish == null) {
        await col.add({
          ...data,
          'isAvailable': true,
          'stock': 999,
          'availableStock': 999,
          'quantityAvailable': 999,
          'reservedCount': 0,
          'ratingsAverage': 0.0,
          'ratingsCount': 0,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await col.doc(widget.dish!.id).update(data);
      }
      if (!mounted) return;
      boSnack(context, widget.dish == null ? 'ts_dish_added'.tr() : 'ts_dish_saved'.tr(), error: false);
      Navigator.pop(context, true);
    } catch (_) {
      if (mounted) boSnack(context, 'ts_action_failed'.tr());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: Column(
        children: [
          TsTopBar(
            title: widget.dish == null ? 'ts_add_dish'.tr() : 'ts_edit_dish'.tr(),
            close: true,
            centerTitle: true,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                SizedBox(
                  height: 96,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      GestureDetector(
                        onTap: _addPhoto,
                        child: TsDashedBox(
                          color: BoColors.terracotta,
                          padding: EdgeInsets.zero,
                          child: SizedBox(
                            width: 96,
                            height: 96,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.add_a_photo_outlined, color: BoColors.terracotta),
                                const SizedBox(height: 4),
                                Text('ts_add_photo'.tr(),
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: BoColors.terracotta)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      for (var i = 0; i < _existing.length; i++)
                        _thumb(TsImage(url: _existing[i], width: 96, height: 96, radius: BorderRadius.circular(16)),
                            () => setState(() => _existing.removeAt(i))),
                      for (var i = 0; i < _photos.length; i++)
                        _thumb(
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: FutureBuilder<Uint8List>(
                              future: _photos[i].readAsBytes(),
                              builder: (_, s) => s.hasData
                                  ? Image.memory(s.data!, width: 96, height: 96, fit: BoxFit.cover)
                                  : Container(width: 96, height: 96, color: BoColors.tasteTint),
                            ),
                          ),
                          () => setState(() => _photos.removeAt(i)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _label('ts_dish_name'.tr()),
                TextField(controller: _name, maxLength: 60, decoration: tsInputDecoration('ts_dish_name_hint'.tr())),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _label('ts_price'.tr()),
                        TextField(
                          controller: _price,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                          decoration: tsInputDecoration('0.00').copyWith(prefixText: 'â‚¬ '),
                        ),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _label('ts_per'.tr()),
                        DropdownButtonFormField<String>(
                          initialValue: _soldAs,
                          decoration: tsInputDecoration(''),
                          dropdownColor: BoColors.card,
                          items: [
                            for (final u in kSoldAsUnits)
                              DropdownMenuItem(value: u, child: Text('ts_unit_$u'.tr())),
                          ],
                          onChanged: (v) => setState(() => _soldAs = v ?? 'portion'),
                        ),
                      ]),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _label('ts_menu_section'.tr()),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in _sections)
                      BoChip(label: sectionLabel(s), selected: _section == s, onTap: () => setState(() => _section = s)),
                  ],
                ),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(child: _label('ts_allergens'.tr())),
                  TsPill(label: 'ts_required'.tr(), bg: BoColors.tasteTint, fg: BoColors.terracotta),
                ]),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    BoChip(
                      label: 'contains_no_allergens'.tr(),
                      selected: _allergensSet && _allergens.isEmpty,
                      showCheck: true,
                      onTap: () => setState(() {
                        _allergens = {};
                        _allergensSet = true;
                      }),
                    ),
                    BoChip(
                      label: _allergens.isEmpty
                          ? 'select_allergens'.tr()
                          : '${_allergens.map(allergenLabel).join(', ')} âœŽ',
                      selected: _allergens.isNotEmpty,
                      onTap: _pickAllergens,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                InkWell(
                  onTap: () => setState(() => _more = !_more),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('ts_more_details'.tr(),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
                          Text('ts_more_details_sub'.tr(), style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                        ]),
                      ),
                      Icon(_more ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: BoColors.text),
                    ]),
                  ),
                ),
                if (_more) ...[
                  const SizedBox(height: 8),
                  _label('ts_description'.tr()),
                  TextField(
                      controller: _desc, maxLines: 3, maxLength: 300, decoration: tsInputDecoration('ts_description_hint'.tr())),
                  const SizedBox(height: 10),
                  _label('ts_diet'.tr()),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final d in _diet.keys)
                      BoChip(
                        label: d.tr(),
                        selected: _diet[d]!,
                        showCheck: true,
                        onTap: () => setState(() => _diet[d] = !_diet[d]!),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  _label('ts_options_sizes'.tr()),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (var i = 0; i < _sizes.length; i++)
                      InputChip(
                        label: Text('${_sizes[i].label} +${eur(context, _sizes[i].extra)}'),
                        backgroundColor: BoColors.card,
                        onDeleted: () => setState(() => _sizes.removeAt(i)),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 16),
                      label: Text('ts_add_size'.tr()),
                      backgroundColor: BoColors.card,
                      onPressed: _addSize,
                    ),
                  ]),
                  const SizedBox(height: 14),
                  _label('ts_quantity_info'.tr()),
                  TextField(controller: _portion, maxLength: 60, decoration: tsInputDecoration('ts_quantity_hint'.tr())),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: _popular,
                    activeTrackColor: BoColors.green,
                    onChanged: (v) => setState(() => _popular = v),
                    title: Text('ts_mark_popular'.tr(),
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: BoColors.text)),
                  ),
                ],
              ],
            ),
          ),
          Container(
            color: BoColors.card,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: SafeArea(
              top: false,
              child: BoPrimaryButton(
                label: widget.dish == null ? 'ts_add_to_menu'.tr() : 'save'.tr(),
                loading: _saving,
                onPressed: _save,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: BoColors.text)),
      );

  Widget _thumb(Widget img, VoidCallback onRemove) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 10),
        child: Stack(children: [
          img,
          PositionedDirectional(
            top: 4,
            end: 4,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
              ),
            ),
          ),
        ]),
      );
}
