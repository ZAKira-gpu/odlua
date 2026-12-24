// ─────────────────────────────────────────
// Widget: HomeStoriesWidget
// Description: Seller stories from our community.
//              - Filtered to registered sellers with real photo/logo.
//              - Ring color indicates category: peach (#EFCBB2) for Taste,
//                sage (#CCDBBE) for Discover.
//              - Completely hidden if no nearby stories within 50 km.
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/stories/story_viewer_screen.dart';
import 'package:odlua/utils/models/chef_story_model.dart';
import 'package:odlua/utils/services/app_content_service.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class HomeStoriesWidget extends StatelessWidget {
  final bool compact;
  final Color? backgroundColor;

  const HomeStoriesWidget({
    super.key,
    this.compact = false,
    this.backgroundColor,
  });

  Color _getRingColor(String categoryOrCuisine) {
    final lower = categoryOrCuisine.toLowerCase();
    if (lower.contains('share')) {
      return const Color(0xFFF4B14C); // Share saffron accent
    }
    if (lower.contains('taste') ||
        lower.contains('restaurant') ||
        lower.contains('bakery')) {
      return const Color(0xFFD9845B); // Taste terracotta accent
    }
    return const Color(0xFF6E9A5A); // Discover sage accent
  }

  /// Story videos exist in EN / DE / FR / AR; other languages fall back to EN.
  static String _videoLang(BuildContext context) {
    final code = context.locale.languageCode.toLowerCase();
    return const {'de', 'fr', 'ar'}.contains(code) ? code.toUpperCase() : 'EN';
  }

  /// All odlua tutorial stories (dashboard ones, or the bundled
  /// Mimo / Tara / Fenn videos as fallback) for the current language.
  static List<ChefStory> tutorialStories(
      BuildContext context, List<RemoteTutorial> remoteList) {
    final lang = context.locale.languageCode.toLowerCase();
    final remote = _fromRemote(remoteList, lang);
    return remote.isNotEmpty
        ? remote
        : _buildDefaultVideoStories(_videoLang(context));
  }

  static List<ChefStory> _buildDefaultVideoStories(String lang) {
    final now = Timestamp.now();
    final expires = Timestamp.fromDate(
      DateTime.now().add(const Duration(days: 365)),
    );
    return [
      ChefStory(
        id: 'default_share_mimo',
        chefId: '',
        chefName: 'Mimo · ${'hub_share'.tr()}',
        chefAvatar: 'assets/illustrations/category_row/hub_share_photo.jpg',
        cuisine: 'hub_share'.tr(),
        category: 'share',
        mediaUrl: 'assets/videos/odlua-Story-Share-Mimo-$lang.mp4',
        caption: 'story_mimo_caption'.tr(),
        createdAt: now,
        expiresAt: expires,
      ),
      ChefStory(
        id: 'default_taste_tara',
        chefId: '',
        chefName: 'Tara · ${'tab_taste'.tr()}',
        chefAvatar: 'assets/illustrations/category_row/hub_taste_photo.jpg',
        cuisine: 'tab_taste'.tr(),
        category: 'taste',
        mediaUrl: 'assets/videos/odlua-Story-Taste-Tara-$lang.mp4',
        caption: 'story_tara_caption'.tr(),
        createdAt: now,
        expiresAt: expires,
      ),
      ChefStory(
        id: 'default_discover_fenn',
        chefId: '',
        chefName: 'Fenn · ${'tab_discover'.tr()}',
        chefAvatar: 'assets/illustrations/category_row/hub_discover_photo.jpg',
        cuisine: 'tab_discover'.tr(),
        category: 'discover',
        mediaUrl: 'assets/videos/odlua-Story-Discover-Fenn-$lang.mp4',
        caption: 'story_fenn_caption'.tr(),
        createdAt: now,
        expiresAt: expires,
      ),
    ];
  }

  static const _hubPhotos = {
    'share': 'assets/illustrations/category_row/hub_share_photo.jpg',
    'taste': 'assets/illustrations/category_row/hub_taste_photo.jpg',
    'discover': 'assets/illustrations/category_row/hub_discover_photo.jpg',
  };

  /// Tutorials managed from the admin dashboard (app_tutorials).
  static List<ChefStory> _fromRemote(List<RemoteTutorial> list, String lang) {
    final now = Timestamp.now();
    final expires = Timestamp.fromDate(
      DateTime.now().add(const Duration(days: 365)),
    );
    return [
      for (final t in list)
        if (t.videoFor(lang).isNotEmpty)
          ChefStory(
            id: 'tutorial_${t.id}',
            chefId: '',
            chefName: pickLang(t.name, lang).isNotEmpty
                ? pickLang(t.name, lang)
                : 'odlua',
            chefAvatar: t.avatarUrl.isNotEmpty
                ? t.avatarUrl
                : (_hubPhotos[t.category] ?? _hubPhotos['share']!),
            cuisine: t.category,
            category: t.category.isNotEmpty ? t.category : 'share',
            mediaUrl: t.videoFor(lang),
            caption: pickLang(t.caption, lang),
            createdAt: now,
            expiresAt: expires,
          ),
    ];
  }

  ImageProvider<Object>? _resolveAvatarProvider(String path) {
    if (path.isEmpty) return null;
    if (path.startsWith('assets/')) return AssetImage(path);
    return CachedNetworkImageProvider(path);
  }

  @override
  Widget build(BuildContext context) {
    // odlua tutorial stories: managed from the dashboard (app_tutorials),
    // falling back to the bundled Mimo / Tara / Fenn videos. Seller stories
    // live in SellerStoriesBar.
    final svc = AppContentService.instance;
    final lang = context.locale.languageCode.toLowerCase();
    return StreamBuilder<List<RemoteTutorial>>(
      stream: svc.tutorials,
      initialData: svc.lastTutorials,
      builder: (context, snap) {
        final remote = _fromRemote(snap.data ?? const [], lang);
        final displayStories = remote.isNotEmpty
            ? remote
            : _buildDefaultVideoStories(_videoLang(context));
        return _buildList(context, displayStories);
      },
    );
  }

  Widget _buildList(BuildContext context, List<ChefStory> displayStories) {
    {
      {
        final horizontalPad = compact ? 16.0 : AppSpacing.screenMarginLarge;
        final avatarRadius = compact ? 23.0 : 30.0;
        final listHeight = compact ? 88.0 : 108.0;

        return Container(
          color: backgroundColor,
          padding: compact ? const EdgeInsets.only(top: 8, bottom: 4) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: listHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                  itemCount: displayStories.length,
                  separatorBuilder: (_, __) =>
                      SizedBox(width: compact ? 14 : AppSpacing.s12),
                  itemBuilder: (context, index) {
                    final story = displayStories[index];
                    final ringColor = _getRingColor(
                      story.category.isNotEmpty
                          ? story.category
                          : story.cuisine,
                    );
                    final avatarProvider =
                        _resolveAvatarProvider(story.chefAvatar);

                    return GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => StoryViewerScreen(
                              stories: displayStories,
                              initialIndex: index,
                            ),
                          ),
                        );
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: ringColor, width: 2.2),
                                ),
                                child: CircleAvatar(
                                  radius: avatarRadius,
                                  backgroundColor: creamColor,
                                  backgroundImage: avatarProvider,
                                  child: avatarProvider == null
                                      ? Text(
                                          story.chefName.isNotEmpty
                                              ? story.chefName[0].toUpperCase()
                                              : 'O',
                                          style: TextStyle(
                                            color: mainColor,
                                            fontWeight: FontWeight.w800,
                                            fontSize: compact ? 16 : 20,
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                              if (story.isVideo)
                                Positioned(
                                  right: -1,
                                  bottom: -1,
                                  child: Container(
                                    width: compact ? 17 : 20,
                                    height: compact ? 17 : 20,
                                    decoration: BoxDecoration(
                                      color: ringColor,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 1.8,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: compact ? 11 : 13,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          SizedBox(height: compact ? 4 : 5),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                                maxWidth: compact ? 72 : 82),
                            child: Text(
                              story.chefName,
                              style: TextStyle(
                                fontSize: compact ? 11 : 11.5,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              if (!compact) const SizedBox(height: AppSpacing.s8),
            ],
          ),
        );
      }
    }
  }
}
