// ─────────────────────────────────────────
// Theme: CustomChipTheme
// Description: Chip styling for tags and filters.
// Contains: lightChipTheme, darkChipTheme
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class NChipTheme {
  NChipTheme._();

  static ChipThemeData lightChipThemeData = ChipThemeData(
    disabledColor: Colors.grey.withValues(alpha: 0.4),
    labelStyle: TextStyle(color: textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
    selectedColor: mainColor,
    secondarySelectedColor: accentColor,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    checkmarkColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
  );

  static ChipThemeData DarkChipThemeData = ChipThemeData(
    disabledColor: Colors.grey,
    labelStyle: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
    selectedColor: mainColor,
    secondarySelectedColor: accentColor,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    checkmarkColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
  );
}