// ─────────────────────────────────────────
// Theme: CustomAppBarTheme
// Description: AppBar styling for light and dark modes.
// Contains: lightAppBarTheme, darkAppBarTheme
// ─────────────────────────────────────────

import 'package:flutter/material.dart';

class NAppBarTheme{
  NAppBarTheme._();

  static const lightAppBarTheme = AppBarTheme(
    elevation: 0,
    centerTitle: false,
    scrolledUnderElevation: 0,
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    iconTheme: IconThemeData(color: Color(0xFF173B2F), size: 24),
    actionsIconTheme: IconThemeData(color: Color(0xFF173B2F), size: 24),
    titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF173B2F))
  );

  static const darkAppBarTheme = AppBarTheme(
      elevation: 0,
      centerTitle: false,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      iconTheme: IconThemeData(color: Colors.black, size: 24),
      actionsIconTheme: IconThemeData(color: Colors.white, size: 24),
      titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white)
  );
}