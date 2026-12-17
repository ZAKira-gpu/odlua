// ─────────────────────────────────────────
// Screen: Review after a completed Taste order.
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';

const kReviewTags = ['tasty', 'good_portion', 'friendly', 'on_time', 'well_packed'];

class TasteReviewScreen extends StatefulWidget {
  final TasteOrder order;
  const TasteReviewScreen({super.key, required this.order});

  @override
  State<TasteReviewScreen> createState() => _TasteReviewScreenState();
}

class _TasteReviewScreenState extends State<TasteReviewScreen> {
  final _text = TextEditingController();
  final _tags = <String>{};
  int _stars = 0;
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_stars == 0) {
      boSnack(context, 'ts_pick_stars'.tr());
      return;
    }
    setState(() => _sending = true);
    try {
      await TasteService.instance.sendReview(
        order: widget.order,
        rating: _stars,
        tags: _tags.toList(),
        text: _text.text,
      );
      if (!mounted) return;
      boSnack(context, 'ts_review_thanks'.tr(), error: false);
      Navigator.pop(context);
    } catch (_) {
      if (mounted) boSnack(context, 'ts_review_failed'.tr());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final img = o.items.isNotEmpty ? o.items.first.image : o.kitchenImage;
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: BoCircleButton(icon: Icons.close_rounded, onTap: () => Navigator.maybePop(context)),
                  ),
                  const SizedBox(height: 16),
                  Center(child: TsImage(url: img, width: 110, height: 110, radius: BorderRadius.circular(55))),
                  const SizedBox(height: 16),
                  Text('ts_review_title'.tr(args: [o.kitchenName]),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: BoColors.text)),
                  const SizedBox(height: 6),
                  Text('ts_review_sub'.tr(),
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: BoColors.muted)),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 1; i <= 5; i++)
                        IconButton(
                          iconSize: 40,
                          onPressed: () => setState(() => _stars = i),
                          icon: Icon(
                            i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                            color: i <= _stars ? TsColors.amber : BoColors.border,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in kReviewTags)
                        BoChip(
                          label: 'ts_tag_$t'.tr(),
                          selected: _tags.contains(t),
                          onTap: () => setState(() => _tags.contains(t) ? _tags.remove(t) : _tags.add(t)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _text,
                    maxLines: 4,
                    maxLength: 500,
                    decoration: tsInputDecoration('ts_review_hint'.tr(args: [o.kitchenName])),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BoPrimaryButton(label: 'ts_send_review'.tr(), loading: _sending, onPressed: _send),
                  const SizedBox(height: 6),
                  Text('ts_review_footer'.tr(), style: const TextStyle(fontSize: 12, color: BoColors.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
