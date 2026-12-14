// ─────────────────────────────────────────
// Onboarding Stages (Screens 1, 2, 3, 4)
// Implements the interactive visual scenes positioned inside the Logo-O
// with exact typography, category chips, shadows, and staggered animation timings.
// ─────────────────────────────────────────

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:odlua/layout/onboarding/onboarding_data.dart';

// ── Shared Card Decoration & Colors ──────────────────────────────────────────
const Color kCardBg = Color(0xFFFFFDF8);
const Color kCardLine = Color(0xFFEDE3C8);
const Color kGreen = Color(0xFF173B2F);
const Color kSaffron = Color(0xFFF4B14C);
const Color kText2 = Color(0xFF3D5A4E);
const Color kText3 = Color(0xFF4A5E54);

final List<BoxShadow> kCardShadow = [
  BoxShadow(
    color: const Color(0xFF173B2F).withValues(alpha: 0.14),
    blurRadius: 28,
    offset: const Offset(0, 12),
  ),
];

final List<BoxShadow> kChatShadow = [
  BoxShadow(
    color: const Color(0xFF173B2F).withValues(alpha: 0.08),
    blurRadius: 14,
    offset: const Offset(0, 6),
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
// STAGE 1: Willkommen (3 Stacked Cards + Near & People Chips)
// ─────────────────────────────────────────────────────────────────────────────
class Screen1WelcomeStage extends StatelessWidget {
  final OnboardingContent content;
  final bool isArabic;

  const Screen1WelcomeStage({
    super.key,
    required this.content,
    required this.isArabic,
  });

  @override
  Widget build(BuildContext context) {
    const cardColors = [
      (dot: Color(0xFFF4B14C), text: Color(0xFF8A5A12)), // Share
      (dot: Color(0xFFE0915F), text: Color(0xFFA04E25)), // Taste
      (dot: Color(0xFF6E9A5A), text: Color(0xFF2F5A2A)), // Discover
    ];

    const cardPhotos = [
      'assets/onboarding/fotos/soup-vorschau.webp',
      'assets/onboarding/fotos/bread-vorschau.webp',
      'assets/onboarding/fotos/honey-vorschau.webp',
    ];

    const cardRotations = [-2.0 * math.pi / 180, 1.5 * math.pi / 180, -1.0 * math.pi / 180];
    const delays = [150, 350, 550];

    return SizedBox(
      width: 320,
      height: 250,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // 3 Stacked Cards
          for (int i = 2; i >= 0; i--)
            Positioned(
              top: 36.0 + (i * 26.0),
              child: Transform.rotate(
                angle: isArabic ? -cardRotations[i] : cardRotations[i],
                child: Container(
                  width: 270,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: kCardBg,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: kCardShadow,
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Image.asset(
                          cardPhotos[i],
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              content.s1Cards[i].title,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: kGreen,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: cardColors[i].dot,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    content.s1Cards[i].sub,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: cardColors[i].text,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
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
              )
                  .animate()
                  .fadeIn(delay: delays[i].ms, duration: 550.ms, curve: const Cubic(0.2, 0.8, 0.2, 1.0))
                  .slideY(begin: 0.15, end: 0, delay: delays[i].ms, duration: 550.ms),
            ),

          // Pop Chip 1: "Near you" / "In deiner Nähe" (Top)
          Positioned(
            top: 6,
            left: isArabic ? null : 12,
            right: isArabic ? 12 : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: kGreen,
                borderRadius: BorderRadius.circular(20),
                boxShadow: kChatShadow,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.location_on, size: 14, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(
                    content.s1ChipNear,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            )
                .animate()
                .fadeIn(delay: 850.ms, duration: 350.ms)
                .scale(begin: const Offset(0.8, 0.8), delay: 850.ms, duration: 350.ms, curve: Curves.easeOutBack),
          ),

          // Pop Chip 2: 3 Faces + "Real people" / "Echte Menschen" (Bottom)
          Positioned(
            bottom: 0,
            right: isArabic ? null : 10,
            left: isArabic ? 10 : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: kCardBg,
                borderRadius: BorderRadius.circular(20),
                boxShadow: kCardShadow,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 48,
                    height: 22,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          child: CircleAvatar(
                            radius: 11,
                            backgroundColor: Colors.white,
                            backgroundImage: AssetImage('assets/onboarding/fotos/fS-vorschau.webp'),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          child: CircleAvatar(
                            radius: 11,
                            backgroundColor: Colors.white,
                            backgroundImage: AssetImage('assets/onboarding/fotos/fR-vorschau.webp'),
                          ),
                        ),
                        Positioned(
                          left: 28,
                          child: CircleAvatar(
                            radius: 11,
                            backgroundColor: Colors.white,
                            backgroundImage: AssetImage('assets/onboarding/fotos/fJ-vorschau.webp'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    content.s1ChipPeople,
                    style: const TextStyle(
                      color: kGreen,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            )
                .animate()
                .fadeIn(delay: 1050.ms, duration: 350.ms)
                .scale(begin: const Offset(0.8, 0.8), delay: 1050.ms, duration: 350.ms, curve: Curves.easeOutBack),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STAGE 2: Share (Listing Card + Chat Conversation + Distance Chip)
// ─────────────────────────────────────────────────────────────────────────────
class Screen2ShareStage extends StatelessWidget {
  final OnboardingContent content;
  final bool isArabic;

  const Screen2ShareStage({
    super.key,
    required this.content,
    required this.isArabic,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 310,
      height: 260,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1. Listing Offer Card (delay 100ms)
          Positioned(
            top: 4,
            left: 14,
            right: 14,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: kCardBg,
                borderRadius: BorderRadius.circular(16),
                boxShadow: kCardShadow,
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/onboarding/fotos/soup-vorschau.webp',
                      width: 40,
                      height: 40,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          content.s2Listing.title,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: kGreen,
                          ),
                          maxLines: 1,
                        ),
                        Text(
                          content.s2Listing.meta,
                          style: const TextStyle(
                            fontSize: 11,
                            color: kText3,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFBEFD6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      content.s2Listing.badge,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF8A5A12),
                      ),
                    ),
                  ),
                ],
              ),
            )
                .animate()
                .fadeIn(delay: 100.ms, duration: 550.ms)
                .slideY(begin: 0.12, end: 0, delay: 100.ms, duration: 550.ms),
          ),

          // 2. Chat Bubble 1: Neighbour (delay 600ms)
          Positioned(
            top: 74,
            left: isArabic ? null : 8,
            right: isArabic ? 8 : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const CircleAvatar(
                  radius: 13,
                  backgroundImage: AssetImage('assets/onboarding/fotos/fS-vorschau.webp'),
                ),
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(maxWidth: 220),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: kCardBg,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: kChatShadow,
                  ),
                  child: Text(
                    content.s2Chat[0].text,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: kGreen,
                    ),
                  ),
                ),
              ],
            )
                .animate()
                .fadeIn(delay: 600.ms, duration: 500.ms)
                .slideY(begin: 0.15, end: 0, delay: 600.ms, duration: 500.ms),
          ),

          // 3. Chat Bubble 2: Me (Green) + Read Status Pill (delay 1300ms & 1800ms)
          Positioned(
            top: 124,
            right: isArabic ? null : 8,
            left: isArabic ? 8 : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  constraints: const BoxConstraints(maxWidth: 230),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: kGreen,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: kChatShadow,
                  ),
                  child: Text(
                    content.s2Chat[1].text,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                )
                    .animate()
                    .fadeIn(delay: 1300.ms, duration: 500.ms)
                    .slideY(begin: 0.15, end: 0, delay: 1300.ms, duration: 500.ms),
                const SizedBox(height: 3),
                if (content.s2Chat[1].status != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: kCardBg.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${content.s2Chat[1].status} ✓✓',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: kText3,
                      ),
                    ),
                  )
                      .animate()
                      .fadeIn(delay: 1800.ms, duration: 400.ms)
                      .scale(begin: const Offset(0.9, 0.9), delay: 1800.ms, duration: 400.ms),
              ],
            ),
          ),

          // 4. Chat Bubble 3: Neighbour (delay 2300ms)
          Positioned(
            top: 188,
            left: isArabic ? null : 8,
            right: isArabic ? 8 : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const CircleAvatar(
                  radius: 13,
                  backgroundImage: AssetImage('assets/onboarding/fotos/fS-vorschau.webp'),
                ),
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(maxWidth: 220),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: kCardBg,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: kChatShadow,
                  ),
                  child: Text(
                    content.s2Chat[2].text,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: kGreen,
                    ),
                  ),
                ),
              ],
            )
                .animate()
                .fadeIn(delay: 2300.ms, duration: 500.ms)
                .slideY(begin: 0.15, end: 0, delay: 2300.ms, duration: 500.ms),
          ),

          // 5. Pop Chip: "Two doors down" (delay 2800ms)
          Positioned(
            bottom: 0,
            right: isArabic ? null : 12,
            left: isArabic ? 12 : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: kCardBg,
                borderRadius: BorderRadius.circular(20),
                boxShadow: kCardShadow,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: kSaffron,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    content.s2ChipDistance,
                    style: const TextStyle(
                      color: kGreen,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            )
                .animate()
                .fadeIn(delay: 2800.ms, duration: 350.ms)
                .scale(begin: const Offset(0.8, 0.8), delay: 2800.ms, duration: 350.ms, curve: Curves.easeOutBack),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STAGE 3: Taste (Push Notification + Order Card with 3 Steps + Message)
// ─────────────────────────────────────────────────────────────────────────────
class Screen3TasteStage extends StatelessWidget {
  final OnboardingContent content;
  final bool isArabic;

  const Screen3TasteStage({
    super.key,
    required this.content,
    required this.isArabic,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 310,
      height: 260,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1. Order Card (delay 100ms)
          Positioned(
            top: 56,
            left: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kCardBg,
                borderRadius: BorderRadius.circular(18),
                boxShadow: kCardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          'assets/onboarding/fotos/mezze-vorschau.webp',
                          width: 46,
                          height: 46,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF7E6D8),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                content.s3Order.tag,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFA04E25),
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              content.s3Order.title,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: kGreen,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              content.s3Order.meta,
                              style: const TextStyle(
                                fontSize: 11,
                                color: kText3,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(color: kCardLine, height: 1),
                  const SizedBox(height: 10),

                  // 3 Order Steps
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Step 1: Ordered ✓
                      Row(
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                              color: Color(0xFF3B6D11),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.check, size: 10, color: Colors.white),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            content.s3Order.steps[0],
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF3B6D11),
                            ),
                          ),
                        ],
                      ),
                      // Step 2: Cooking ● (pulsing dot)
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: kSaffron,
                              shape: BoxShape.circle,
                            ),
                          )
                              .animate(onPlay: (c) => c.repeat(reverse: true))
                              .scale(
                                begin: const Offset(0.85, 0.85),
                                end: const Offset(1.35, 1.35),
                                duration: 800.ms,
                                curve: Curves.easeInOut,
                              ),
                          const SizedBox(width: 5),
                          Text(
                            content.s3Order.steps[1],
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF8A5A12),
                            ),
                          ),
                        ],
                      ),
                      // Step 3: Ready ○
                      Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade400, width: 1.5),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            content.s3Order.steps[2],
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            )
                .animate()
                .fadeIn(delay: 100.ms, duration: 550.ms)
                .slideY(begin: 0.15, end: 0, delay: 100.ms, duration: 550.ms),
          ),

          // 2. Message Quote (delay 700ms)
          Positioned(
            top: 202,
            left: 20,
            right: 20,
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 14,
                  backgroundImage: AssetImage('assets/onboarding/fotos/fR-vorschau.webp'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: kCardBg,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: kChatShadow,
                    ),
                    child: Text(
                      '„${content.s3Message}“',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w600,
                        color: kGreen,
                      ),
                      maxLines: 2,
                    ),
                  ),
                ),
              ],
            )
                .animate()
                .fadeIn(delay: 700.ms, duration: 500.ms)
                .slideY(begin: 0.15, end: 0, delay: 700.ms, duration: 500.ms),
          ),

          // 3. Push Notification (drops from top -40pt at delay 2000ms)
          Positioned(
            top: 0,
            left: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: kCardBg,
                borderRadius: BorderRadius.circular(14),
                boxShadow: kCardShadow,
              ),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: const BoxDecoration(
                      color: kGreen,
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Text('o', style: TextStyle(color: kSaffron, fontWeight: FontWeight.w900, fontSize: 16)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              content.s3Push.sender,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: kGreen,
                              ),
                            ),
                            Text(
                              content.s3Push.time,
                              style: const TextStyle(fontSize: 10, color: Colors.grey),
                            ),
                          ],
                        ),
                        Text(
                          content.s3Push.text,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: kText2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
                .animate()
                .fadeIn(delay: 2000.ms, duration: 600.ms)
                .slideY(begin: -0.6, end: 0, delay: 2000.ms, duration: 600.ms, curve: Curves.easeOutCubic),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STAGE 4: Discover (Profile Card + Quote + Verification Stamp + Distance Chip)
// ─────────────────────────────────────────────────────────────────────────────
class Screen4DiscoverStage extends StatelessWidget {
  final OnboardingContent content;
  final bool isArabic;

  const Screen4DiscoverStage({
    super.key,
    required this.content,
    required this.isArabic,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 310,
      height: 260,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1. Profile Card (delay 100ms)
          Positioned(
            top: 24,
            left: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kCardBg,
                borderRadius: BorderRadius.circular(18),
                boxShadow: kCardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        radius: 23,
                        backgroundImage: AssetImage('assets/onboarding/fotos/honey-vorschau.webp'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    content.s4Profile.name,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: kGreen,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE7EDDD),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    content.s4Profile.badge,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF2F5A2A),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              content.s4Profile.meta,
                              style: const TextStyle(
                                fontSize: 11,
                                color: kText3,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final prod in content.s4Profile.products) ...[
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F1EA),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            prod,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: kGreen,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            )
                .animate()
                .fadeIn(delay: 100.ms, duration: 550.ms)
                .slideY(begin: 0.15, end: 0, delay: 100.ms, duration: 550.ms),
          ),

          // 2. Farmer Quote (delay 700ms)
          Positioned(
            top: 154,
            left: 18,
            right: 18,
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 14,
                  backgroundImage: AssetImage('assets/onboarding/fotos/fJ-vorschau.webp'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: kCardBg,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: kChatShadow,
                    ),
                    child: Text(
                      '„${content.s4Quote}“',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w600,
                        color: kGreen,
                      ),
                      maxLines: 2,
                    ),
                  ),
                ),
              ],
            )
                .animate()
                .fadeIn(delay: 700.ms, duration: 500.ms)
                .slideY(begin: 0.15, end: 0, delay: 700.ms, duration: 500.ms),
          ),

          // 3. Stamp / Seal: "Verified by odlua" (delay 1300ms, bounce)
          Positioned(
            top: 86,
            right: isArabic ? null : 16,
            left: isArabic ? 16 : null,
            child: Transform.rotate(
              angle: 10.0 * math.pi / 180.0,
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: kSaffron,
                  shape: BoxShape.circle,
                  border: Border.all(color: kGreen, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: kGreen.withValues(alpha: 0.15),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Center(
                  child: Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: kGreen,
                        width: 1.5,
                        style: BorderStyle.solid,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.verified, size: 16, color: kGreen),
                        const SizedBox(height: 2),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            content.s4Seal,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              color: kGreen,
                              height: 1.05,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
                .animate()
                .fadeIn(delay: 1300.ms, duration: 200.ms)
                .scale(begin: const Offset(1.7, 1.7), end: const Offset(1.0, 1.0), delay: 1300.ms, duration: 500.ms, curve: Curves.elasticOut),
          ),

          // 4. Pop Chip: "2 km from you" (delay 1800ms)
          Positioned(
            bottom: 4,
            left: isArabic ? null : 14,
            right: isArabic ? 14 : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: kCardBg,
                borderRadius: BorderRadius.circular(20),
                boxShadow: kCardShadow,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: kSaffron,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    content.s4ChipDistance,
                    style: const TextStyle(
                      color: kGreen,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            )
                .animate()
                .fadeIn(delay: 1800.ms, duration: 350.ms)
                .scale(begin: const Offset(0.8, 0.8), delay: 1800.ms, duration: 350.ms, curve: Curves.easeOutBack),
          ),
        ],
      ),
    );
  }
}
