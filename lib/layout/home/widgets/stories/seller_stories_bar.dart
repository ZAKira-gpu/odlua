// ─────────────────────────────────────────
// Widget: SellerStoriesBar
// Description: 24h stories posted by approved sellers (Taste / Discover /
//              Share businesses). One bubble per seller, newest first,
//              O-shaped photo with a category-coloured ring (saffron-free
//              grey line once seen). Approved sellers get a "Your story"
//              bubble to publish. The odlua tutorials (Mimo / Tara / Fenn …)
//              are combined into one "odlua" bubble, first in line.
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:odlua/layout/home/widgets/stories/home_stories_widget.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:odlua/layout/stories/create_story_screen.dart';
import 'package:odlua/layout/stories/story_viewer_screen.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/utils/cubit/states.dart';
import 'package:odlua/utils/models/chef_story_model.dart';
import 'package:odlua/utils/services/app_content_service.dart';

class SellerStoriesBar extends StatefulWidget {
  const SellerStoriesBar({super.key});

  @override
  State<SellerStoriesBar> createState() => _SellerStoriesBarState();
}

class _SellerStoriesBarState extends State<SellerStoriesBar> {
  late final Stream<QuerySnapshot> _stream = FirebaseFirestore.instance
      .collection('chef_stories')
      .where('expiresAt', isGreaterThan: Timestamp.now())
      .limit(60)
      .snapshots();

  Set<String> _seen = {};

  @override
  void initState() {
    super.initState();
    _loadSeen();
  }

  Future<void> _loadSeen() async {
    final s = await SellerService.instance.seenStories();
    if (mounted) setState(() => _seen = s);
  }

  /// Groups live seller stories: one list per seller, sellers ordered by
  /// their newest story; stories inside a group oldest → newest.
  List<List<ChefStory>> _group(List<ChefStory> all) {
    final map = <String, List<ChefStory>>{};
    for (final s in all) {
      if (s.chefId.isEmpty || s.isExpired || s.mediaUrl.isEmpty) continue;
      map.putIfAbsent(s.chefId, () => []).add(s);
    }
    final groups = map.values.toList();
    for (final g in groups) {
      g.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
    groups.sort((a, b) => b.last.createdAt.compareTo(a.last.createdAt));
    // Unseen sellers first, keeping recency order inside each half.
    final unseen = groups.where((g) => g.any((s) => !_seen.contains(s.id))).toList();
    final seen = groups.where((g) => g.every((s) => _seen.contains(s.id))).toList();
    return [...unseen, ...seen];
  }

  Future<void> _open(List<List<ChefStory>> groups, int groupIndex) async {
    final flat = groups.expand((g) => g).toList();
    var start = 0;
    for (var i = 0; i < groupIndex; i++) {
      start += groups[i].length;
    }
    // Jump to the first unseen story of that seller, like Instagram.
    final g = groups[groupIndex];
    final firstUnseen = g.indexWhere((s) => !_seen.contains(s.id));
    if (firstUnseen > 0) start += firstUnseen;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => StoryViewerScreen(stories: flat, initialIndex: start)),
    );
    await SellerService.instance.markSeen(g.map((s) => s.id));
    _loadSeen();
  }

  Future<void> _openTutorials(List<ChefStory> tutorials) async {
    if (tutorials.isEmpty) return;
    final firstUnseen = tutorials.indexWhere((s) => !_seen.contains(s.id));
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoryViewerScreen(
          stories: tutorials,
          initialIndex: firstUnseen > 0 ? firstUnseen : 0,
        ),
      ),
    );
    await SellerService.instance.markSeen(tutorials.map((s) => s.id));
    _loadSeen();
  }

  @override
  Widget build(BuildContext context) {
    final content = AppContentService.instance;
    return StreamBuilder<List<RemoteTutorial>>(
      stream: content.tutorials,
      initialData: content.lastTutorials,
      builder: (context, tutSnap) {
        final tutorials = HomeStoriesWidget.tutorialStories(
            context, tutSnap.data ?? const []);
        return _buildBar(context, tutorials);
      },
    );
  }

  Widget _buildBar(BuildContext context, List<ChefStory> tutorials) {
    return BlocBuilder<OdluaCubit, OdluaStates>(
      builder: (context, _) {
        final u = OdluaCubit.get(context).userModel;
        final canPost = u?.businessApproved == true;
        return StreamBuilder<QuerySnapshot>(
          stream: _stream,
          builder: (context, snap) {
            final stories = (snap.hasData && !snap.hasError)
                ? snap.data!.docs.map(ChefStory.fromFirestore).toList()
                : <ChefStory>[];
            final groups = _group(stories);
            if (groups.isEmpty && !canPost && tutorials.isEmpty) {
              return const SizedBox.shrink();
            }

            final myIndex = u == null ? -1 : groups.indexWhere((g) => g.first.chefId == (u.uID ?? ''));
            final others = [
              for (var i = 0; i < groups.length; i++)
                if (i != myIndex) i,
            ];

            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Row(children: [
                      Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsetsDirectional.only(end: 7),
                        decoration: const BoxDecoration(color: SpColors.saffron, shape: BoxShape.circle),
                      ),
                      Text('story_bar_title'.tr(),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: SpColors.green)),
                    ]),
                  ),
                  SizedBox(
                    height: 112,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        if (tutorials.isNotEmpty)
                          _bubble(
                            label: 'odlua',
                            image: 'assets/logos/app_icon_1024.png',
                            initial: 'odlua',
                            ring: tutorials.any((s) => !_seen.contains(s.id))
                                ? SpColors.saffron
                                : SpColors.line,
                            onTap: () => _openTutorials(tutorials),
                          ),
                        if (canPost)
                          _bubble(
                            label: 'story_your'.tr(),
                            image: myIndex >= 0
                                ? groups[myIndex].last.chefAvatar
                                : ((u?.image ?? '').isNotEmpty ? u!.image! : ''),
                            initial: (u?.businessName ?? u?.name ?? 'O'),
                            ring: myIndex >= 0 ? SpTint.of(u?.businessPillar ?? 'taste').arc : SpColors.line,
                            showAdd: true,
                            onTap: myIndex >= 0
                                ? () => _ownOptions(groups, myIndex)
                                : () => _create(),
                          ),
                        for (final i in others)
                          _bubble(
                            label: _shortName(groups[i].last.chefName),
                            image: groups[i].last.chefAvatar,
                            initial: groups[i].last.chefName,
                            ring: groups[i].any((s) => !_seen.contains(s.id))
                                ? SpTint.of(groups[i].last.category).arc
                                : SpColors.line,
                            onTap: () => _open(groups, i),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _shortName(String n) => n.split('·').first.trim();

  Future<void> _create() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateStoryScreen()));
  }

  void _ownOptions(List<List<ChefStory>> groups, int myIndex) {
    showModalBottomSheet(
      context: context,
      backgroundColor: SpColors.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: SpColors.line, borderRadius: BorderRadius.circular(4)),
            ),
            ListTile(
              leading: const Icon(Icons.play_circle_outline_rounded, color: SpColors.green),
              title: Text('story_view_mine'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: SpColors.green)),
              onTap: () {
                Navigator.pop(ctx);
                _open(groups, myIndex);
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_circle_outline_rounded, color: SpColors.green),
              title: Text('story_add_new'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: SpColors.green)),
              onTap: () {
                Navigator.pop(ctx);
                _create();
              },
            ),
          ]),
        ),
      ),
    );
  }

  Widget _bubble({
    required String label,
    required String image,
    required String initial,
    required Color ring,
    required VoidCallback onTap,
    bool showAdd = false,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: SizedBox(
            width: 74,
            child: Column(children: [
              Stack(clipBehavior: Clip.none, children: [
                SizedBox(
                  width: 68,
                  height: 76,
                  child: OFrame(
                    border: 3,
                    borderColor: ring,
                    child: OFrame(
                      border: 2.5,
                      child: image.startsWith('assets/')
                          ? Image.asset(image, fit: BoxFit.cover)
                          : image.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: image,
                              memCacheWidth: 220,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => _initial(initial),
                            )
                          : _initial(initial),
                    ),
                  ),
                ),
                if (showAdd)
                  PositionedDirectional(
                    end: -2,
                    bottom: -2,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: SpColors.green,
                        shape: BoxShape.circle,
                        border: Border.all(color: SpColors.paper, width: 2),
                      ),
                      child: const Icon(Icons.add_rounded, size: 16, color: SpColors.saffron),
                    ),
                  ),
              ]),
              const SizedBox(height: 6),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: SpColors.green)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _initial(String name) => Container(
        color: SpColors.cream,
        alignment: Alignment.center,
        child: Text(name.isNotEmpty ? name.characters.first.toUpperCase() : 'O',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: SpColors.green)),
      );
}
