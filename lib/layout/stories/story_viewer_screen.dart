// ─────────────────────────────────────────
// Screen: StoryViewerScreen
// Description: Instagram-style full-screen viewer for 24-hour chef stories
//              and odlua category video stories (image + MP4 video support).
// Features: Segmented timer bars synced to video duration, pause on hold,
//           mute toggle, tap to advance, category explore CTA / chef reply.
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/layout/chat/chat_conversation/chat_conversation_screen.dart';
import 'package:odlua/layout/dishes/dishes_screen/dishes_screens.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/models/chef_story_model.dart';
import 'package:video_player/video_player.dart';

class StoryViewerScreen extends StatefulWidget {
  final List<ChefStory> stories;
  final int initialIndex;

  const StoryViewerScreen({
    super.key,
    required this.stories,
    this.initialIndex = 0,
  });

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen>
    with SingleTickerProviderStateMixin {
  late int _currentIndex;
  late AnimationController _animController;
  final TextEditingController _replyController = TextEditingController();
  bool _isLiked = false;

  VideoPlayerController? _videoController;
  bool _isVideoReady = false;
  bool _videoError = false;
  bool _isMuted = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.stories.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.stories.length - 1);
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );

    _animController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _nextStory();
      }
    });

    if (widget.stories.isNotEmpty) {
      _loadCurrentStoryMedia();
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _disposeVideoController();
    _animController.dispose();
    _replyController.dispose();
    super.dispose();
  }

  void _disposeVideoController() {
    final old = _videoController;
    _videoController = null;
    if (old != null) {
      old.pause();
      old.dispose();
    }
  }

  Future<void> _loadCurrentStoryMedia() async {
    final gen = ++_loadGeneration;
    final story = widget.stories[_currentIndex];

    _animController.stop();
    _animController.reset();
    _disposeVideoController();

    if (!mounted) return;
    setState(() {
      _isVideoReady = false;
      _videoError = false;
    });

    if (!story.isVideo) {
      _animController.duration = const Duration(seconds: 6);
      _animController.forward();
      return;
    }

    final controller = story.isLocalMedia
        ? VideoPlayerController.asset(story.mediaUrl)
        : VideoPlayerController.networkUrl(Uri.parse(story.mediaUrl));

    try {
      await controller.initialize();
      if (gen != _loadGeneration || !mounted) {
        await controller.dispose();
        return;
      }

      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      await controller.setLooping(false);

      final dur = controller.value.duration;
      _animController.duration =
          dur > Duration.zero ? dur : const Duration(seconds: 6);

      _videoController = controller;
      setState(() {
        _isVideoReady = true;
      });

      await controller.play();
      if (gen == _loadGeneration && mounted) {
        _animController.forward();
      }
    } catch (e) {
      DebugHelper.logError('Story video error: $e');
      await controller.dispose();
      if (gen == _loadGeneration && mounted) {
        setState(() {
          _videoError = true;
        });
        _animController.duration = const Duration(seconds: 6);
        _animController.forward();
      }
    }
  }

  void _nextStory() {
    if (_currentIndex < widget.stories.length - 1) {
      setState(() {
        _currentIndex++;
        _isLiked = false;
      });
      _loadCurrentStoryMedia();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _prevStory() {
    if (_currentIndex > 0) {
      setState(() {
        _currentIndex--;
        _isLiked = false;
      });
    }
    _loadCurrentStoryMedia();
  }

  void _pause() {
    _animController.stop();
    _videoController?.pause();
  }

  void _resume() {
    if (!widget.stories[_currentIndex].isVideo || _isVideoReady || _videoError) {
      _animController.forward();
      _videoController?.play();
    }
  }

  Future<void> _toggleMute() async {
    setState(() => _isMuted = !_isMuted);
    await _videoController?.setVolume(_isMuted ? 0.0 : 1.0);
  }

  ImageProvider<Object>? _avatarProvider(String avatar) {
    if (avatar.isEmpty) return null;
    if (avatar.startsWith('assets/')) return AssetImage(avatar);
    return CachedNetworkImageProvider(avatar);
  }

  String _ctaLabelForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'share':
        return 'story_cta_share'.tr();
      case 'taste':
        return 'story_cta_taste'.tr();
      case 'discover':
        return 'story_cta_discover'.tr();
      default:
        return 'explore_share'.tr();
    }
  }

  Widget _buildMediaContent(ChefStory story) {
    if (story.mediaUrl.isEmpty) {
      return Container(
        color: const Color(0xFF1E293B),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(32),
        child: Text(
          story.caption,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
      );
    }

    if (story.isVideo) {
      if (_videoError) {
        return const Center(
          child: Icon(Icons.videocam_off_rounded, color: Colors.white54, size: 56),
        );
      }
      final vc = _videoController;
      if (!_isVideoReady || vc == null || !vc.value.isInitialized) {
        return const Center(
          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
        );
      }
      final ratio = vc.value.aspectRatio > 0 ? vc.value.aspectRatio : (9 / 16);
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: AspectRatio(
          aspectRatio: ratio,
          child: VideoPlayer(vc),
        ),
      );
    }

    if (story.isLocalMedia) {
      return Image.asset(
        story.mediaUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const Center(
          child: Icon(Icons.broken_image, color: Colors.white54, size: 60),
        ),
      );
    }

    return CachedNetworkImage(memCacheWidth: 1080, 
      imageUrl: story.mediaUrl,
      fit: BoxFit.cover,
      placeholder: (_, __) => const Center(
        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
      ),
      errorWidget: (_, __, ___) => const Center(
        child: Icon(Icons.broken_image, color: Colors.white54, size: 60),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.stories.isEmpty) return const SizedBox.shrink();
    final story = widget.stories[_currentIndex];
    final avatar = _avatarProvider(story.chefAvatar);

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTapDown: (details) {
          final width = MediaQuery.of(context).size.width;
          if (details.globalPosition.dx < width * 0.3) {
            _prevStory();
          } else if (details.globalPosition.dx > width * 0.7) {
            _nextStory();
          }
        },
        onLongPressStart: (_) => _pause(),
        onLongPressEnd: (_) => _resume(),
        onVerticalDragEnd: (details) {
          if (details.primaryVelocity != null && details.primaryVelocity! > 200) {
            Navigator.pop(context);
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Media (Video or Image)
            _buildMediaContent(story),

            // Top gradient for readable header
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 140,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.black87, Colors.transparent],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),

            // Bottom gradient for caption & reply
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 200,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.transparent, Colors.black87],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),

            // Progress Indicators (Instagram-style)
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              left: 12,
              right: 12,
              child: Row(
                children: List.generate(widget.stories.length, (index) {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2.0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: AnimatedBuilder(
                          animation: _animController,
                          builder: (context, child) {
                            double value = 0.0;
                            if (index < _currentIndex) {
                              value = 1.0;
                            } else if (index == _currentIndex) {
                              value = _animController.value;
                            }
                            return LinearProgressIndicator(
                              value: value,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.3),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                              minHeight: 2.5,
                            );
                          },
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),

            // Header: Avatar, Name, Category/Time, Sound & Close
            Positioned(
              top: MediaQuery.of(context).padding.top + 20,
              left: 16,
              right: 12,
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: Colors.grey.shade800,
                    backgroundImage: avatar,
                    child: avatar == null
                        ? Text(
                            story.chefName.isNotEmpty
                                ? story.chefName[0].toUpperCase()
                                : 'O',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          story.chefName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (story.cuisine.isNotEmpty)
                          Text(
                            story.isShowcaseStory
                                ? story.cuisine
                                : '${story.cuisine} • ${story.timeAgo}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (story.isVideo)
                    IconButton(
                      icon: Icon(
                        _isMuted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      onPressed: _toggleMute,
                    ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 24),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Caption & Interactive Footer
            Positioned(
              bottom: MediaQuery.of(context).padding.bottom + 16,
              left: 16,
              right: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (story.caption.isNotEmpty && story.mediaUrl.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        story.caption,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Action CTA / Reply & Like bar
                  Row(
                    children: [
                      Expanded(
                        child: story.isShowcaseStory
                            ? ElevatedButton.icon(
                                onPressed: () {
                                  _pause();
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => DishesScreen(
                                        initialFilter: story.category,
                                        lockedCategory: story.category,
                                      ),
                                    ),
                                  ).then((_) => _resume());
                                },
                                icon: const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  _ctaLabelForCategory(story.category),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.92),
                                  foregroundColor: const Color(0xFF173B2F),
                                  minimumSize: const Size.fromHeight(44),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  elevation: 0,
                                ),
                              )
                            : GestureDetector(
                                onTap: () {
                                  _pause();
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ChatConversationScreen(
                                        chatId: '',
                                        recipientId: story.chefId,
                                        recipientName: story.chefName,
                                      ),
                                    ),
                                  ).then((_) => _resume());
                                },
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.5),
                                    ),
                                    color: Colors.black.withValues(alpha: 0.3),
                                  ),
                                  alignment: Alignment.centerLeft,
                                  child: Row(
                                    children: [
                                      Icon(
                                        Iconsax.message,
                                        color:
                                            Colors.white.withValues(alpha: 0.8),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'Send message to ${story.chefName}...',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: Colors.white
                                                .withValues(alpha: 0.8),
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        onPressed: () {
                          setState(() => _isLiked = !_isLiked);
                        },
                        icon: Icon(
                          _isLiked ? Icons.favorite : Icons.favorite_border,
                          color: _isLiked ? Colors.redAccent : Colors.white,
                          size: 28,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
