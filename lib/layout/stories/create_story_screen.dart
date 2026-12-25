// ─────────────────────────────────────────
// Screen: CreateStoryScreen
// Description: Approved sellers (Taste / Discover / Share businesses)
//              publish a 24h photo or video story. Shown on the home
//              stories bar, their seller page, and pushed to followers.
// ─────────────────────────────────────────

import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/taste/taste_models.dart' show bizKey;
import 'package:image_picker/image_picker.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:video_player/video_player.dart';

class CreateStoryScreen extends StatefulWidget {
  const CreateStoryScreen({super.key});

  @override
  State<CreateStoryScreen> createState() => _CreateStoryScreenState();
}

class _CreateStoryScreenState extends State<CreateStoryScreen> {
  final _caption = TextEditingController();
  final _picker = ImagePicker();
  File? _file;
  bool _isVideo = false;
  VideoPlayerController? _preview;
  bool _uploading = false;
  double _progress = 0;

  @override
  void dispose() {
    _caption.dispose();
    _preview?.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool error = true}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? SpColors.danger : SpColors.green,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ));
  }

  Future<void> _pick({required bool video, required ImageSource source}) async {
    try {
      final XFile? x = video
          ? await _picker.pickVideo(source: source, maxDuration: const Duration(seconds: 30))
          : await _picker.pickImage(source: source, maxWidth: 1440, maxHeight: 1440, imageQuality: 82);
      if (x == null) return;
      final f = File(x.path);
      if (video && await f.length() > 40 * 1024 * 1024) {
        _snack('story_video_too_big'.tr());
        return;
      }
      await _preview?.dispose();
      _preview = null;
      if (video) {
        final c = VideoPlayerController.file(f);
        await c.initialize();
        await c.setLooping(true);
        await c.setVolume(0);
        await c.play();
        _preview = c;
      }
      setState(() {
        _file = f;
        _isVideo = video;
      });
    } catch (e) {
      if (mounted) _snack('story_failed'.tr());
    }
  }

  void _chooseSource() {
    showModalBottomSheet(
      context: context,
      backgroundColor: SpColors.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        Widget tile(IconData i, String k, bool video, ImageSource s) => ListTile(
              leading: Icon(i, color: SpColors.green),
              title: Text(k.tr(), style: const TextStyle(fontWeight: FontWeight.w800, color: SpColors.green)),
              onTap: () {
                Navigator.pop(ctx);
                _pick(video: video, source: s);
              },
            );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: SpColors.line, borderRadius: BorderRadius.circular(4)),
              ),
              tile(Icons.photo_camera_outlined, 'story_take_photo', false, ImageSource.camera),
              tile(Icons.videocam_outlined, 'story_record_video', true, ImageSource.camera),
              tile(Icons.photo_library_outlined, 'story_gallery_photo', false, ImageSource.gallery),
              tile(Icons.video_library_outlined, 'story_gallery_video', true, ImageSource.gallery),
            ]),
          ),
        );
      },
    );
  }

  Future<void> _publish() async {
    if (_file == null) {
      _snack('story_pick_media'.tr());
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() {
      _uploading = true;
      _progress = 0;
    });
    try {
      final db = FirebaseFirestore.instance;
      final d = (await db.collection('users').doc(user.uid).get()).data() ?? {};
      if (d['businessApproved'] != true) {
        _snack('story_sellers_only'.tr());
        return;
      }
      String s(String k) => (d[k] ?? '').toString().trim();
      final name = s('businessName').isNotEmpty ? s('businessName') : (s('chefName').isNotEmpty ? s('chefName') : s('name'));
      final avatar = s('portrait').isNotEmpty ? s('portrait') : (s('image').isNotEmpty ? s('image') : s('profileImage'));
      final pillar = s('businessPillar').isNotEmpty ? s('businessPillar') : 'taste';
      final cuisines = d['cuisines'];
      final cuisine = cuisines is List && cuisines.isNotEmpty ? cuisines.first.toString() : s('cuisine');

      final ext = _isVideo ? 'mp4' : 'jpg';
      final ref = FirebaseStorage.instance
          .ref('stories/${user.uid}/${DateTime.now().millisecondsSinceEpoch}.$ext');
      final task = ref.putFile(
        _file!,
        SettableMetadata(contentType: _isVideo ? 'video/mp4' : 'image/jpeg'),
      );
      task.snapshotEvents.listen((e) {
        if (e.totalBytes > 0 && mounted) setState(() => _progress = e.bytesTransferred / e.totalBytes);
      });
      await task;
      final url = await ref.getDownloadURL();

      final now = DateTime.now();
      await db.collection('chef_stories').add({
        'chefId': user.uid,
        'chefName': name.isNotEmpty ? name : 'Odlua',
        'chefAvatar': avatar,
        'cuisine': cuisine,
        'category': pillar,
        'mediaUrl': url,
        'mediaType': _isVideo ? 'video' : 'image',
        'caption': _caption.text.trim(),
        'createdAt': Timestamp.fromDate(now),
        'expiresAt': Timestamp.fromDate(now.add(const Duration(hours: 24))),
        'likesCount': 0,
        'viewedBy': [],
      });
      if (!mounted) return;
      _snack('story_published'.tr(), error: false);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack('story_failed'.tr());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = OdluaCubit.get(context).userModel;
    final approved = u?.businessApproved == true;
    final tint = SpTint.of(u?.businessPillar ?? 'taste');

    return Scaffold(
      backgroundColor: SpColors.paper,
      appBar: AppBar(
        backgroundColor: tint.bg,
        title: Text('story_create_title'.tr()),
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: !approved
          ? _gate()
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  Text('story_create_sub'.tr(),
                      style: const TextStyle(fontSize: 14, height: 1.45, color: SpColors.text2)),
                  const SizedBox(height: 16),
                  Semantics(
                    button: true,
                    label: 'story_tap_add'.tr(),
                    child: GestureDetector(
                      onTap: _uploading ? null : _chooseSource,
                      child: AspectRatio(
                        aspectRatio: 9 / 13,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Container(
                            decoration: BoxDecoration(
                              color: tint.bg,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: SpColors.line),
                            ),
                            child: Stack(fit: StackFit.expand, children: [
                              if (_file != null && !_isVideo) Image.file(_file!, fit: BoxFit.cover),
                              if (_file != null && _isVideo && _preview != null)
                                FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                    width: _preview!.value.size.width,
                                    height: _preview!.value.size.height,
                                    child: VideoPlayer(_preview!),
                                  ),
                                ),
                              if (_file == null)
                                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  Container(
                                    width: 72,
                                    height: 72,
                                    decoration: BoxDecoration(color: tint.shape, shape: BoxShape.circle),
                                    child: const Icon(Icons.add_a_photo_outlined, color: SpColors.green, size: 32),
                                  ),
                                  const SizedBox(height: 14),
                                  Text('story_tap_add'.tr(),
                                      style: const TextStyle(
                                          fontSize: 16, fontWeight: FontWeight.w900, color: SpColors.green)),
                                  const SizedBox(height: 4),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 24),
                                    child: Text(bizKey('story_tap_add_sub', u?.businessPillar == 'discover').tr(),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 12.5, color: SpColors.text2)),
                                  ),
                                ]),
                              if (_file != null)
                                PositionedDirectional(
                                  top: 12,
                                  end: 12,
                                  child: Container(
                                    width: 44,
                                    height: 44,
                                    decoration: const BoxDecoration(color: SpColors.paper, shape: BoxShape.circle),
                                    child: const Icon(Icons.edit_rounded, color: SpColors.green, size: 20),
                                  ),
                                ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(children: [
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsetsDirectional.only(end: 6),
                      decoration: const BoxDecoration(color: SpColors.saffron, shape: BoxShape.circle),
                    ),
                    Text('story_caption'.tr(),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: SpColors.green)),
                  ]),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _caption,
                    maxLines: 3,
                    maxLength: 160,
                    style: const TextStyle(fontSize: 15, color: SpColors.green, fontWeight: FontWeight.w600),
                    decoration: InputDecoration(
                      hintText: 'story_caption_hint'.tr(),
                      hintStyle: const TextStyle(color: Color(0xFF6B7A73), fontSize: 13.5),
                      filled: true,
                      fillColor: SpColors.cream,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: SpColors.line)),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: SpColors.line)),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: const BorderSide(color: SpColors.green, width: 1.6)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: tint.chip, borderRadius: BorderRadius.circular(20)),
                    child: Row(children: [
                      const Icon(Icons.schedule_rounded, color: SpColors.green, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('story_24h_note'.tr(),
                            style: const TextStyle(fontSize: 12.5, height: 1.4, color: SpColors.green)),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _uploading ? null : _publish,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: SpColors.green,
                        disabledBackgroundColor: SpColors.green.withValues(alpha: .5),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      ),
                      child: _uploading
                          ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(color: SpColors.cream, strokeWidth: 2.4),
                              ),
                              const SizedBox(width: 10),
                              Text('${(_progress * 100).round()}%',
                                  style: const TextStyle(color: SpColors.cream, fontWeight: FontWeight.w800)),
                            ])
                          : Text('story_publish'.tr(),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: SpColors.cream)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _gate() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.storefront_outlined, size: 56, color: SpColors.green),
            const SizedBox(height: 14),
            Text('story_sellers_only'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: SpColors.green)),
          ]),
        ),
      );
}
