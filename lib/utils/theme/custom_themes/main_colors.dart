// ─────────────────────────────────────────
// Theme: MainColors
// Description: Primary brand colour (#197533) and derived palette.
// Contains: mainColor, MaterialColor swatch
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:hexcolor/hexcolor.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// ODLUA BRAND DESIGN SYSTEM - Matched to odlua-test.carrd.co
// ═══════════════════════════════════════════════════════════════════════════════

abstract final class MainColors {
  // Primary brand color - Deep Heritage Forest Emerald (--g: #173B2F)
  static final HexColor mainColor = HexColor('#173B2F');
  static final HexColor mainColorLight = HexColor('#265E4B');
  static final HexColor mainColorDark = HexColor('#0D241C');

  // Accent colors - Warm Saffron Gold (--a: #F4B14C) & Terracotta
  static final HexColor accentColor = HexColor('#F4B14C');
  static final HexColor accentGold = HexColor('#F4B14C');
  static final HexColor secondaryColor = HexColor('#D9845B');
  static final HexColor terracottaColor = HexColor('#D9845B');
  static final HexColor discoveryColor = HexColor('#6E9A5A');
  static final HexColor sageColor = HexColor('#6E9A5A');

  // Surfaces & Backgrounds - Warm Ivory & Soft Pearl (--c: #F7F2E2, --p: #FFFDF8)
  static final HexColor creamColor = HexColor('#F7F2E2');
  static final HexColor pearlColor = HexColor('#FFFDF8');
  static final HexColor backgroundColor = HexColor('#FBF8EE');
  static final HexColor secondaryBackgroundColor = HexColor('#F7F2E2');
  static final HexColor surfaceColor = HexColor('#FFFDF8');
  static final HexColor cardColor = HexColor('#FFFDF8');

  // Section Pastel Tints (from Carrd 3-pillars: Share, Taste, Discover)
  static final HexColor shareTint = HexColor('#FBEFD6');
  static final HexColor tasteTint = HexColor('#F7E6D8');
  static final HexColor discTint = HexColor('#E7EDDD');
  static final HexColor chipShare = HexColor('#FBE6BC');
  static final HexColor chipTaste = HexColor('#F6DCCB');
  static final HexColor chipDisc = HexColor('#DCE7D1');

  // Text hierarchy - Deep Emerald & Muted Tones
  static final HexColor textPrimary = HexColor('#173B2F');
  static final HexColor textSecondary = HexColor('#455A51');
  static final HexColor textTertiary = HexColor('#7C8B84');
  static final HexColor textColor = HexColor('#173B2F');
  static final HexColor secondaryTextColor = HexColor('#5A6E65');
  static final HexColor hintTextColor = HexColor('#7C8B84');

  // Status colors - Feedback
  static final HexColor successMessageColor = HexColor('#10B981');
  static final HexColor warningMessageColor = HexColor('#F59E0B');
  static final HexColor errorMessageColor = HexColor('#EF4444');
  static final HexColor infoColor = HexColor('#3B82F6');

  static final HexColor primaryButtonColor = mainColor;
  static final HexColor secondaryButtonColor = accentColor;
}

// ─────────────────────────────────────────────────────────────────────────────
// Top-level variables for backwards compatibility with legacy codebase
// ─────────────────────────────────────────────────────────────────────────────
var mainColor = MainColors.mainColor;
var mainColorLight = MainColors.mainColorLight;
var mainColorDark = MainColors.mainColorDark;

var accentColor = MainColors.accentColor;
var accentGold = MainColors.accentGold;
var secondaryColor = MainColors.secondaryColor;
var discoveryColor = MainColors.discoveryColor;

var creamColor = MainColors.creamColor;
var pearlColor = MainColors.pearlColor;
var backgroundColor = MainColors.backgroundColor;
var secondaryBackgroundColor = MainColors.secondaryBackgroundColor;
var surfaceColor = MainColors.surfaceColor;
var cardColor = MainColors.cardColor;

var shareTint = MainColors.shareTint;
var tasteTint = MainColors.tasteTint;
var discTint = MainColors.discTint;
var chipShare = MainColors.chipShare;
var chipTaste = MainColors.chipTaste;
var chipDisc = MainColors.chipDisc;

var textPrimary = MainColors.textPrimary;
var textSecondary = MainColors.textSecondary;
var textTertiary = MainColors.textTertiary;
var textColor = MainColors.textColor;
var secondaryTextColor = MainColors.secondaryTextColor;

var successMessageColor = MainColors.successMessageColor;
var warningMessageColor = MainColors.warningMessageColor;
var errorMessageColor = MainColors.errorMessageColor;
var infoColor = MainColors.infoColor;

var primaryButtonColor = MainColors.primaryButtonColor;
var secondaryButtonColor = MainColors.secondaryButtonColor;

// Ambient Emerald Shadows
var shadow = HexColor('#173B2F').withValues(alpha: 0.08);
var shadowLight = HexColor('#173B2F').withValues(alpha: 0.04);
var shadowMedium = HexColor('#173B2F').withValues(alpha: 0.14);
var hintTextColor = MainColors.hintTextColor;

// Glassmorphism colors
var glassWhite = Colors.white.withValues(alpha: 0.85);
var glassBorder = HexColor('#173B2F').withValues(alpha: 0.12);








// var lightTextColor = Colors.black;
// var darkTextColor = Colors.white;
// // var mainColor = const Color(0xFFF94144);
// // var mainColor = const Color(0xFFFFA729);
// var mainColor = const Color(0xFF556b2f);
// var secondaryColor = const Color(0xFF9370db);
// var backgroundColor = const Color(0xFFFFFFFF);
// // var backgroundColor = const Color(0xFFFDF6EC);