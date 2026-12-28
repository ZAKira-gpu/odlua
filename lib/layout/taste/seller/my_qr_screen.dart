// Seller dashboard → "My QR code" (DEV-NOTES-QR.md).
// One fixed link go.odlua.com/<slug>; the files (post, story, table card A6,
// poster A3) are rendered on the server in the language the seller picks.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:odlua/layout/chat/widgets/full_screen_image_viewer.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';
import 'package:odlua/utils/helpers/qr_link_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class MyQrScreen extends StatefulWidget {
  const MyQrScreen({super.key});

  @override
  State<MyQrScreen> createState() => _MyQrScreenState();
}

const _langs = {'de': 'Deutsch', 'en': 'English', 'fr': 'Français', 'ar': 'العربية'};
// key, preview file, s-code
const _formats = [
  ('post', 'post', 'p'),
  ('story', 'story', 's'),
  ('table', 'table_preview', 't'),
  ('poster', 'poster_preview', 'w'),
];

class _MyQrScreenState extends State<MyQrScreen> {
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  final _district = TextEditingController();
  bool _districtLoaded = false;
  bool _requested = false;
  String _busy = '';
  int _tab = 0;

  DocumentReference<Map<String, dynamic>> get _userRef =>
      FirebaseFirestore.instance.collection('users').doc(_uid);

  @override
  void initState() {
    super.initState();
    _request();
  }

  @override
  void dispose() {
    _district.dispose();
    super.dispose();
  }

  Future<void> _request({bool retry = false}) async {
    if (_uid.isEmpty) return;
    _requested = true;
    try {
      await FirebaseFunctions.instance.httpsCallable('requestMyQr').call({'retry': retry});
    } catch (e) {
      debugPrint('requestMyQr failed: $e');
      if (mounted && retry) boSnack(context, 'ts_action_failed'.tr());
    }
  }

  Future<void> _setLang(String lang) => _userRef.set({'qrLang': lang}, SetOptions(merge: true));

  Future<void> _saveDistrict() async {
    FocusScope.of(context).unfocus();
    await _userRef.set({'qrDistrict': _district.text.trim()}, SetOptions(merge: true));
    if (mounted) boSnack(context, 'qr_saved'.tr(), error: false);
  }

  Future<Uint8List?> _fetchBytes(String url) async {
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) return null;
    return res.bodyBytes;
  }

  Future<void> _saveFile(String key, String url, String fileName, String ext) async {
    if (_busy.isNotEmpty) return;
    setState(() => _busy = key);
    try {
      final bytes = await _fetchBytes(url);
      if (bytes == null) throw StateError('download');
      final savedPath = await FilePicker.saveFile(
        dialogTitle: fileName,
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: [ext],
        bytes: bytes,
      );
      if (savedPath != null && mounted) {
        boSnack(context, 'qr_downloaded'.tr(), error: false);
      }
    } catch (e) {
      debugPrint('QR save failed: $e');
      if (mounted) boSnack(context, 'ts_action_failed'.tr());
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _shareFile(String key, String url, String fileName, String mime, String text) async {
    if (_busy.isNotEmpty) return;
    setState(() => _busy = key);
    try {
      final bytes = await _fetchBytes(url);
      if (bytes == null) throw StateError('download');
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/$fileName');
      await f.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(f.path, mimeType: mime)], text: text);
    } catch (e) {
      debugPrint('QR share failed: $e');
      if (mounted) boSnack(context, 'ts_action_failed'.tr());
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: SafeArea(
        child: Column(children: [
          TsTopBar(title: 'qr_title'.tr(), close: true, centerTitle: true),
          Expanded(
            child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _userRef.snapshots(),
              builder: (context, snap) {
                final d = snap.data?.data() ?? {};
                if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: BoColors.green));
                return _body(context, d);
              },
            ),
          ),
        ]),
      ),
    );
  }

  Widget _body(BuildContext context, Map<String, dynamic> d) {
    final slug = (d['qrSlug'] ?? '').toString();
    final qr = d['qr'] is Map ? Map<String, dynamic>.from(d['qr']) : <String, dynamic>{};
    final files = qr['files'] is Map ? Map<String, dynamic>.from(qr['files']) : <String, dynamic>{};
    final status = (qr['status'] ?? '').toString();
    final lang = (d['qrLang'] ?? qr['lang'] ?? 'de').toString();
    final name = (d['businessName'] ?? d['chefName'] ?? d['name'] ?? '').toString();
    if (!_districtLoaded) {
      _districtLoaded = true;
      final addr = d['pickupAddress'] is Map ? d['pickupAddress'] as Map : const {};
      _district.text = (d['qrDistrict'] ?? qr['district'] ?? addr['city'] ?? '').toString();
    }
    final rendering = status == 'pending' || (status.isEmpty && _requested);
    final link = slug.isEmpty ? '' : QrLinkService.linkFor(slug);

    final (key, previewKey, _) = _formats[_tab];
    final preview = (files[previewKey] ?? '').toString();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // Preview
        BoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < _formats.length; i++)
                BoChip(
                  label: 'qr_fmt_${_formats[i].$1}'.tr(),
                  selected: _tab == i,
                  onTap: () => setState(() => _tab = i),
                ),
            ]),
            const SizedBox(height: 12),
            AspectRatio(
              aspectRatio: switch (key) { 'story' => 1080 / 1920, 'post' => 1080 / 1350, _ => 105 / 148 },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  color: BoColors.border.withValues(alpha: 0.4),
                  child: preview.isEmpty || rendering
                      ? _placeholder(status, rendering)
                      : GestureDetector(
                          onTap: () => openImageViewer(context, [preview]),
                          child: Image.network(preview, fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => _placeholder(status, false)),
                        ),
                ),
              ),
            ),
            if (status == 'error' && !rendering) ...[
              const SizedBox(height: 10),
              TsOutlineButton(
                label: 'qr_retry'.tr(),
                icon: Icons.refresh_rounded,
                onTap: () => _request(retry: true),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 12),

        // Share & download
        BoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _h('qr_share_download'.tr()),
            const SizedBox(height: 10),
            _action('post', Icons.image_outlined, 'qr_share_post'.tr(), files['post'], 'odlua-$slug-post.png',
                'image/png', name, link),
            _action('story', Icons.smartphone_rounded, 'qr_share_story'.tr(), files['story'],
                'odlua-$slug-story.png', 'image/png', name, link),
            _action('table', Icons.table_restaurant_outlined, 'qr_pdf_table'.tr(), files['table'],
                'odlua-$slug-table-card-A6.pdf', 'application/pdf', name, link),
            _action('poster', Icons.picture_as_pdf_outlined, 'qr_pdf_poster'.tr(), files['poster'],
                'odlua-$slug-poster-A3.pdf', 'application/pdf', name, link),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: TsColors.noteBg, borderRadius: BorderRadius.circular(12)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.print_outlined, size: 20, color: BoColors.green),
                const SizedBox(width: 10),
                Expanded(child: Text('qr_print_tip'.tr(), style: const TextStyle(fontSize: 13, color: BoColors.text))),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),

        // Language + district
        BoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _h('qr_language'.tr()),
            const SizedBox(height: 4),
            Text('qr_language_sub'.tr(), style: const TextStyle(fontSize: 13, color: BoColors.muted)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in _langs.entries)
                BoChip(label: e.value, selected: lang == e.key, onTap: rendering ? null : () => _setLang(e.key)),
            ]),
            const SizedBox(height: 16),
            _h('qr_district'.tr()),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _district,
                  maxLength: 40,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _saveDistrict(),
                  decoration: tsInputDecoration('qr_district_hint'.tr()).copyWith(counterText: ''),
                ),
              ),
              const SizedBox(width: 8),
              TsSmallButton(label: 'save'.tr(), onTap: rendering ? null : _saveDistrict),
            ]),
          ]),
        ),
        const SizedBox(height: 12),

        // Link
        if (link.isNotEmpty)
          BoCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _h('qr_your_link'.tr()),
              const SizedBox(height: 8),
              Directionality(
                textDirection: ui.TextDirection.ltr,
                child: SelectableText(link.replaceFirst('https://', ''),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: BoColors.green)),
              ),
              const SizedBox(height: 4),
              Text('qr_link_fixed'.tr(), style: const TextStyle(fontSize: 12, color: BoColors.muted)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                TsOutlineButton(
                  label: 'qr_copy'.tr(),
                  icon: Icons.copy_rounded,
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: link));
                    if (mounted) boSnack(this.context, 'qr_copied'.tr(), error: false);
                  },
                ),
                TsOutlineButton(
                  label: 'bo_share_link'.tr(),
                  icon: Icons.link_rounded,
                  onTap: () => Share.share('${'bo_share_text'.tr(args: [name])}\n$link'),
                ),
              ]),
            ]),
          ),
        const SizedBox(height: 12),
        _Stats(uid: _uid),
      ],
    );
  }

  Widget _h(String t) =>
      Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text));

  Widget _placeholder(String status, bool rendering) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (rendering) const CircularProgressIndicator(color: BoColors.green),
            if (!rendering) const Icon(Icons.qr_code_2_rounded, size: 56, color: BoColors.muted),
            const SizedBox(height: 12),
            Text(
              rendering ? 'qr_generating'.tr() : (status == 'error' ? 'qr_error'.tr() : 'qr_not_ready'.tr()),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: BoColors.muted),
            ),
          ]),
        ),
      );

  Widget _action(String key, IconData icon, String label, dynamic url, String file, String mime, String name,
      String link) {
    final u = (url ?? '').toString();
    final isPdf = mime == 'application/pdf';
    final ext = isPdf ? 'pdf' : 'png';
    final shareText = '${'bo_share_text'.tr(args: [name])}\n$link';
    final busyPrimary = _busy == key;
    final busyAlt = _busy == '${key}_alt';
    final busy = busyPrimary || busyAlt;
    void onPrimary() => isPdf ? _saveFile(key, u, file, ext) : _shareFile(key, u, file, mime, shareText);
    void onAlt() => isPdf ? _shareFile('${key}_alt', u, file, mime, shareText) : _saveFile('${key}_alt', u, file, ext);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: BoColors.bg,
        borderRadius: BorderRadius.circular(14),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: const BorderRadiusDirectional.horizontal(start: Radius.circular(14)).resolve(Directionality.of(context)),
                onTap: u.isEmpty || busy ? null : onPrimary,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 6, 10),
                    child: Row(children: [
                      Icon(icon, color: u.isEmpty ? BoColors.muted : BoColors.green),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(label,
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: u.isEmpty ? BoColors.muted : BoColors.text)),
                      ),
                      if (busyPrimary)
                        const SizedBox(
                            width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: BoColors.green))
                      else
                        Icon(isPdf ? Icons.download_rounded : Icons.ios_share_rounded,
                            size: 20, color: u.isEmpty ? BoColors.muted : BoColors.green),
                    ]),
                  ),
                ),
              ),
            ),
            Container(width: 1, height: 28, color: BoColors.border),
            InkWell(
              borderRadius: const BorderRadiusDirectional.horizontal(end: Radius.circular(14)).resolve(Directionality.of(context)),
              onTap: u.isEmpty || busy ? null : onAlt,
              child: SizedBox(
                width: 48,
                height: 52,
                child: Center(
                  child: busyAlt
                      ? const SizedBox(
                          width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: BoColors.green))
                      : Icon(isPdf ? Icons.ios_share_rounded : Icons.download_rounded,
                          size: 20, color: u.isEmpty ? BoColors.muted : BoColors.green),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  final String uid;
  const _Stats({required this.uid});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('qr_stats').doc(uid).snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data() ?? {};
        final visits = d['visits'] is Map ? Map<String, dynamic>.from(d['visits']) : <String, dynamic>{};
        final orders = d['orders'] is Map ? Map<String, dynamic>.from(d['orders']) : <String, dynamic>{};
        int n(Map m, String k) => (m[k] as num?)?.toInt() ?? 0;
        TableRow row(String label, String k, {bool bold = false}) {
          final style = TextStyle(
              fontSize: 14, fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: BoColors.text);
          return TableRow(children: [
            Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(label, style: style)),
            Text('${n(visits, k)}', textAlign: TextAlign.end, style: style),
            Text('${n(orders, k)}', textAlign: TextAlign.end, style: style),
          ]);
        }

        const head = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: BoColors.muted);
        return BoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('qr_stats'.tr(),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text)),
            const SizedBox(height: 8),
            Table(
              columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(1), 2: FlexColumnWidth(1)},
              children: [
                TableRow(children: [
                  const SizedBox(),
                  Text('qr_visits'.tr(), textAlign: TextAlign.end, style: head),
                  Text('qr_orders'.tr(), textAlign: TextAlign.end, style: head),
                ]),
                row('qr_fmt_post'.tr(), 'p'),
                row('qr_fmt_story'.tr(), 's'),
                row('qr_fmt_table'.tr(), 't'),
                row('qr_fmt_poster'.tr(), 'w'),
                row('qr_total'.tr(), 'total', bold: true),
              ],
            ),
          ]),
        );
      },
    );
  }
}
