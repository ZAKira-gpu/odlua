// ─────────────────────────────────────────
// Widget: CompactFilterSheet
// Description: Compact bottom sheet filter for Explore screen:
//              - Distance slider (1 km to 50 km, default 50 km)
//              - Category selection (All, Share, Taste, Discover)
//              - Reset and Apply buttons
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class CompactFilterSheet extends StatefulWidget {
  final double currentDistance;
  final String currentCategory;
  final String? lockedCategory;
  final bool isDistanceFilterActive;

  const CompactFilterSheet({
    super.key,
    required this.currentDistance,
    required this.currentCategory,
    this.lockedCategory,
    this.isDistanceFilterActive = false,
  });

  static Future<Map<String, dynamic>?> show(
    BuildContext context, {
    required double currentDistance,
    required String currentCategory,
    String? lockedCategory,
    bool isDistanceFilterActive = false,
  }) {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CompactFilterSheet(
        currentDistance: currentDistance,
        currentCategory: currentCategory,
        lockedCategory: lockedCategory,
        isDistanceFilterActive: isDistanceFilterActive,
      ),
    );
  }

  @override
  State<CompactFilterSheet> createState() => _CompactFilterSheetState();
}

class _CompactFilterSheetState extends State<CompactFilterSheet> {
  late double _distance;
  late String _category;
  late bool _distanceActive;

  double get _maxDistanceForCategory {
    final cat = widget.lockedCategory ?? _category;
    if (cat == 'discover' || cat == 'all') {
      return 400.0;
    }
    return 50.0;
  }

  @override
  void initState() {
    super.initState();
    _category = widget.lockedCategory ?? widget.currentCategory;
    _distanceActive = widget.isDistanceFilterActive;
    final maxDist = _maxDistanceForCategory;
    _distance = widget.currentDistance.clamp(1.0, maxDist);
  }

  void _onCategoryChanged(String newCategory) {
    setState(() {
      _category = newCategory;
      final maxDist = _maxDistanceForCategory;
      if (_distance > maxDist) {
        _distance = maxDist;
      }
    });
  }

  void _reset() {
    setState(() {
      _category = widget.lockedCategory ?? 'all';
      _distance = _maxDistanceForCategory;
      _distanceActive = false;
    });
  }

  void _apply() {
    Navigator.pop(context, {
      'distance': _distance,
      'category': _category,
      'distanceApplied': _distanceActive,
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF1E293B) : surfaceColor;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final maxDist = _maxDistanceForCategory;
    final isCategoryLocked = widget.lockedCategory != null;

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.only(
          left: AppSpacing.s20,
          right: AppSpacing.s20,
          top: AppSpacing.s16,
          bottom: AppSpacing.s20 + bottomInset,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 24,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: textSecondary.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'filter'.tr(),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                TextButton(
                  onPressed: _reset,
                  child: Text(
                    'reset'.tr(),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),

            // Distance Slider Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'distance'.tr(),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: creamColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: mainColor.withValues(alpha: 0.1)),
                  ),
                  child: Text(
                    _distanceActive ? '${_distance.toInt()} km' : 'tab_all'.tr(),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: mainColor,
                    ),
                  ),
                ),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: mainColor,
                inactiveTrackColor: creamColor,
                thumbColor: mainColor,
                overlayColor: mainColor.withValues(alpha: 0.12),
                trackHeight: 6,
              ),
              child: Slider(
                value: _distance.clamp(1.0, maxDist),
                min: 1.0,
                max: maxDist,
                divisions: maxDist > 100 ? (maxDist / 10).toInt() : (maxDist - 1).toInt(),
                onChanged: (val) => setState(() {
                  _distance = val;
                  _distanceActive = true;
                }),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('1 km', style: TextStyle(fontSize: 11, color: textSecondary)),
                  Text('${maxDist.toInt()} km', style: TextStyle(fontSize: 11, color: textSecondary)),
                ],
              ),
            ),

            // Category Option (Item 7: shown in Explore; on a category page, shows only that category)
            if (!isCategoryLocked) ...[
              const SizedBox(height: AppSpacing.s20),
              Text(
                'category'.tr(),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.s10),
              Row(
                children: [
                  _buildCategoryChip('all', 'tab_all'.tr()),
                  const SizedBox(width: 8),
                  _buildCategoryChip('share', 'hub_share'.tr()),
                  const SizedBox(width: 8),
                  _buildCategoryChip('taste', 'tab_taste'.tr()),
                  const SizedBox(width: 8),
                  _buildCategoryChip('discover', 'tab_discover'.tr()),
                ],
              ),
            ],
            const SizedBox(height: 24),

            // Apply Button (Item 10: Lifted cleanly above bottom bar, never clips text)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _apply,
                style: ElevatedButton.styleFrom(
                  backgroundColor: mainColor,
                  foregroundColor: creamColor,
                  minimumSize: const Size(double.infinity, 52),
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'apply_filter'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, height: 1.2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChip(String id, String label) {
    final isSelected = _category == id;
    return Expanded(
      child: GestureDetector(
        onTap: () => _onCategoryChanged(id),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? mainColor : creamColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? mainColor : mainColor.withValues(alpha: 0.1),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              color: isSelected ? creamColor : textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
