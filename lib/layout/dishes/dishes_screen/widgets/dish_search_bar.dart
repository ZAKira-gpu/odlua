// ─────────────────────────────────────────
// Widget: DishSearchBar
// Description: Search input at the top of the dishes screen.
// Contains: Search field, debounced query callback
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class DishesScreenSearchBar extends StatefulWidget {
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? hintText;

  const DishesScreenSearchBar({
    super.key,
    required this.onChanged,
    this.onSubmitted,
    this.hintText,
  });

  @override
  State<DishesScreenSearchBar> createState() => _DishesScreenSearchBarState();
}

class _DishesScreenSearchBarState extends State<DishesScreenSearchBar> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _controller.clear();
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: MainColors.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: MainColors.mainColor.withValues(alpha: 0.12),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: MainColors.mainColor.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        onChanged: (value) {
          setState(() {});
          widget.onChanged(value);
        },
        onSubmitted: widget.onSubmitted,
        decoration: InputDecoration(
          hintText: widget.hintText ?? 'search_dishes_hint'.tr(),
          hintStyle: TextStyle(
            color: MainColors.textTertiary,
            fontSize: 14,
            fontWeight: FontWeight.w400,
          ),
          prefixIcon: Icon(Icons.search_rounded, color: MainColors.mainColor),
          suffixIcon: _controller.text.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.clear_rounded, color: MainColors.textTertiary),
                  onPressed: _clearSearch,
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        style: TextStyle(
          fontSize: 15,
          color: MainColors.textPrimary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}