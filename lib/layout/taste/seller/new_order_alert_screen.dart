// ─────────────────────────────────────────
// Screen: New order alert (seller). Full-screen dark green, countdown to accept,
// items, note, "Ready in" chips, Decline / Accept.
// ─────────────────────────────────────────

import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';

class NewOrderAlertScreen extends StatefulWidget {
  final TasteOrder order;
  final int defaultMinutes;
  final bool isDiscover;
  const NewOrderAlertScreen({
    super.key,
    required this.order,
    this.defaultMinutes = 20,
    this.isDiscover = false,
  });

  @override
  State<NewOrderAlertScreen> createState() => _NewOrderAlertScreenState();
}

class _NewOrderAlertScreenState extends State<NewOrderAlertScreen> {
  static const _choices = [10, 15, 20, 30];
  late int _mins;
  Timer? _tick;
  bool _busy = false;

  bool get _isDiscover => widget.isDiscover || widget.order.isDiscover;

  @override
  void initState() {
    super.initState();
    _mins = _choices.reduce((a, b) => (a - widget.defaultMinutes).abs() <= (b - widget.defaultMinutes).abs() ? a : b);
    HapticFeedback.heavyImpact();
    if (!_isDiscover) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {});
        if (_left == Duration.zero) {
          _tick?.cancel();
        }
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Duration get _left {
    final d = widget.order.acceptDeadline;
    if (d == null) return const Duration(minutes: kAcceptWindowMinutes);
    final l = d.difference(DateTime.now());
    return l.isNegative ? Duration.zero : l;
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await TasteService.instance.acceptOrder(widget.order, _isDiscover ? null : _mins);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        boSnack(context, 'ts_action_failed'.tr());
      }
    }
  }

  Future<void> _decline() async {
    final ok = await tsConfirm(context,
        title: 'ts_decline_title'.tr(), message: 'ts_decline_msg'.tr(), confirm: 'ts_decline'.tr());
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await TasteService.instance.declineOrder(widget.order);
      if (mounted) Navigator.pop(context, false);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        boSnack(context, 'ts_action_failed'.tr());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final hasTimer = !_isDiscover;
    final left = _left;
    final expired = hasTimer && left == Duration.zero;
    final mm = left.inMinutes.toString();
    final ss = (left.inSeconds % 60).toString().padLeft(2, '0');
    final progress = left.inSeconds / (kAcceptWindowMinutes * 60);
    final readyAt = DateTime.now().add(Duration(minutes: _mins));
    final when = o.scheduledFor != null
        ? 'ts_scheduled_for'.tr(args: [hhmm(o.scheduledFor)])
        : 'ts_asap'.tr().toLowerCase();

    return Scaffold(
      backgroundColor: BoColors.green,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                children: [
                  Row(
                    children: [
                      BoCircleButton(
                        icon: Icons.close_rounded,
                        background: Colors.white,
                        onTap: () => Navigator.pop(context),
                      ),
                      const Spacer(),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('🔔 ${'ts_new_order_caps'.tr()}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: TsColors.amber)),
                  const SizedBox(height: 16),
                  if (hasTimer) ...[
                    Center(
                      child: SizedBox(
                        width: 140,
                        height: 140,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CircularProgressIndicator(
                              value: progress.clamp(0, 1),
                              strokeWidth: 8,
                              backgroundColor: Colors.white12,
                              color: TsColors.amber,
                            ),
                            Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('$mm:$ss',
                                      style: const TextStyle(
                                          fontSize: 34, fontWeight: FontWeight.w800, color: Colors.white)),
                                  Text(expired ? 'ts_expired'.tr() : 'ts_to_accept'.tr(),
                                      style: const TextStyle(fontSize: 13, color: Colors.white70)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text('${o.customerName} · ${o.numberLabel}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white)),
                  Text('${o.isDelivery ? 'ts_delivery'.tr() : 'ts_pickup'.tr()} · $when',
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Colors.white70)),
                  if (o.isDelivery && o.deliveryAddress.isNotEmpty)
                    Text(o.deliveryAddress,
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.white60)),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: BoColors.card, borderRadius: BorderRadius.circular(18)),
                    child: Column(
                      children: [
                        for (final i in o.items) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${i.qty}×',
                                  style: const TextStyle(
                                      fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.terracotta)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(i.name,
                                        style: const TextStyle(
                                            fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
                                    if (i.size.isNotEmpty || i.note.isNotEmpty)
                                      Text([i.size, if (i.note.isNotEmpty) '“${i.note}”'].where((e) => e.isNotEmpty).join(' · '),
                                          style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                                  ],
                                ),
                              ),
                              Text(eur(context, i.total),
                                  style: const TextStyle(fontSize: 14.5, color: BoColors.text)),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (o.note.isNotEmpty) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                                color: TsColors.noteBg, borderRadius: BorderRadius.circular(10)),
                            child: Text('📝 ${o.note}',
                                style: const TextStyle(fontSize: 13.5, color: TsColors.warnText)),
                          ),
                          const SizedBox(height: 10),
                        ],
                        const Divider(height: 1, color: BoColors.border),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text('ts_total_pay_shop'.tr(),
                                  style: const TextStyle(fontSize: 14, color: BoColors.muted)),
                            ),
                            Text(eur(context, o.total),
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!_isDiscover) ...[
                    const SizedBox(height: 18),
                    Text('ts_ready_in_label'.tr(),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final m in _choices)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: GestureDetector(
                                onTap: () => setState(() => _mins = m),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: _mins == m ? TsColors.amber : Colors.white10,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: _mins == m ? TsColors.amber : Colors.white24),
                                  ),
                                  child: Text('ts_n_min'.tr(args: ['$m']),
                                      style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: _mins == m ? BoColors.green : Colors.white)),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 54,
                      child: OutlinedButton(
                        onPressed: _busy ? null : _decline,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.white54),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: Text('ts_decline'.tr(),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _busy || expired ? null : _accept,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: TsColors.amber,
                          disabledBackgroundColor: TsColors.amber.withValues(alpha: 0.4),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: _busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.4, color: BoColors.green))
                            : Text(
                                _isDiscover ? 'accept'.tr() : 'ts_accept_ready'.tr(args: [hhmm(readyAt)]),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.green)),
                      ),
                    ),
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
