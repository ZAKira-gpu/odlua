// ─────────────────────────────────────────
// Screen: SellerStatsScreen
// Description: Live analytics & statistics for an approved seller
//              (revenue, orders, completion rate, 7-day chart,
//              pickup vs delivery, cash vs card, top items,
//              rating, followers, QR scans) with PDF Download
//              and Print / Share export.
// ─────────────────────────────────────────

import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

class SellerStatsScreen extends StatefulWidget {
  final TasteKitchen kitchen;
  const SellerStatsScreen({super.key, required this.kitchen});

  @override
  State<SellerStatsScreen> createState() => _SellerStatsScreenState();
}

enum _Period { today, week, month, all }

class _StatsSnapshot {
  final _Period period;
  final int completedCount;
  final int cancelledCount;
  final int pendingCount;
  final double revenue;
  final double avgOrder;
  final int decidedCount;
  final int completionRate;
  final int pickupCount;
  final int deliveryCount;
  final int cashCount;
  final int cardCount;
  final List<({String name, int qty, double rev})> topItems;
  final List<({String label, double rev, int count})> days;
  final double maxRev;
  final double reviewAvg;
  final int reviewCount;
  final int followers;
  final int qrVisits;
  final int qrOrders;

  const _StatsSnapshot({
    required this.period,
    required this.completedCount,
    required this.cancelledCount,
    required this.pendingCount,
    required this.revenue,
    required this.avgOrder,
    required this.decidedCount,
    required this.completionRate,
    required this.pickupCount,
    required this.deliveryCount,
    required this.cashCount,
    required this.cardCount,
    required this.topItems,
    required this.days,
    required this.maxRev,
    required this.reviewAvg,
    required this.reviewCount,
    required this.followers,
    required this.qrVisits,
    required this.qrOrders,
  });
}

class _SellerStatsScreenState extends State<SellerStatsScreen> {
  _Period _period = _Period.week;
  bool _exporting = false;

  int _followers = 0;
  double _reviewAvg = 0;
  int _reviewCount = 0;
  int _qrVisits = 0;
  int _qrOrders = 0;
  _StatsSnapshot? _latestSnapshot;

  late final Stream<List<TasteOrder>> _ordersStream =
      TasteService.instance.watchKitchenOrders(widget.kitchen.id);
  late final Future<int> _followersFuture = FirebaseFirestore.instance
      .collection('follows')
      .where('sellerId', isEqualTo: widget.kitchen.id)
      .count()
      .get()
      .then((s) {
        final c = s.count ?? 0;
        _followers = c;
        return c;
      })
      .catchError((_) => 0);
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _qrStatsStream =
      FirebaseFirestore.instance.collection('qr_stats').doc(widget.kitchen.id).snapshots();
  late final Future<({double avg, int count})> _reviewsFuture = FirebaseFirestore.instance
      .collection('reviews')
      .where('chefId', isEqualTo: widget.kitchen.id)
      .get()
      .then((s) {
        var sum = 0.0;
        var count = 0;
        for (final d in s.docs) {
          final r = (d.data()['rating'] as num?)?.toDouble() ?? 0;
          if (r > 0) {
            sum += r;
            count++;
          }
        }
        final res = (avg: count > 0 ? sum / count : 0.0, count: count);
        _reviewAvg = res.avg;
        _reviewCount = res.count;
        return res;
      })
      .catchError((_) => (avg: 0.0, count: 0));

  bool _inPeriod(DateTime? dt) {
    if (_period == _Period.all) return true;
    if (dt == null) return false;
    final now = DateTime.now();
    switch (_period) {
      case _Period.today:
        return dt.year == now.year && dt.month == now.month && dt.day == now.day;
      case _Period.week:
        return dt.isAfter(now.subtract(const Duration(days: 7)));
      case _Period.month:
        return dt.isAfter(now.subtract(const Duration(days: 30)));
      case _Period.all:
        return true;
    }
  }

  _StatsSnapshot _compute(BuildContext context, List<TasteOrder> allOrders, List<TasteOrder> orders) {
    final completed = orders.where((o) => o.status == TasteOrderStatus.completed).toList();
    final cancelled = orders
        .where((o) => o.status == TasteOrderStatus.cancelled || o.status == TasteOrderStatus.notPickedUp)
        .toList();
    final pending = orders.where((o) => o.isActive && !o.isExpired).toList();

    final revenue = completed.fold<double>(0, (s, o) => s + o.total);
    final avgOrder = completed.isNotEmpty ? revenue / completed.length : 0.0;
    final decided = completed.length + cancelled.length;
    final completionRate = decided > 0 ? ((completed.length / decided) * 100).round() : 0;

    final pickupCount = completed.where((o) => !o.isDelivery).length;
    final deliveryCount = completed.where((o) => o.isDelivery).length;
    final cashCount = completed.where((o) => o.paymentMethod != 'card').length;
    final cardCount = completed.where((o) => o.paymentMethod == 'card').length;

    final itemMap = <String, ({String name, int qty, double rev})>{};
    for (final o in completed) {
      for (final it in o.items) {
        final key = it.name.trim().isEmpty ? 'Dish'.tr() : it.name.trim();
        final prev = itemMap[key];
        itemMap[key] = (
          name: key,
          qty: (prev?.qty ?? 0) + it.qty,
          rev: (prev?.rev ?? 0) + (it.unitPrice * it.qty),
        );
      }
    }
    final topItems = itemMap.values.toList()..sort((a, b) => b.qty.compareTo(a.qty));

    final now = DateTime.now();
    final localeCode = context.locale.languageCode == 'ar' ? 'en' : context.locale.languageCode;
    final days = List.generate(7, (i) {
      final d = DateTime(now.year, now.month, now.day).subtract(Duration(days: 6 - i));
      final dayOrders = allOrders.where((o) {
        final c = o.createdAt;
        return o.status == TasteOrderStatus.completed &&
            c != null &&
            c.year == d.year &&
            c.month == d.month &&
            c.day == d.day;
      });
      final rev = dayOrders.fold<double>(0, (s, o) => s + o.total);
      final label = DateFormat.E(localeCode).format(d);
      return (label: label, rev: rev, count: dayOrders.length);
    });
    final maxRev = days.fold<double>(0, (m, d) => d.rev > m ? d.rev : m);

    final snap = _StatsSnapshot(
      period: _period,
      completedCount: completed.length,
      cancelledCount: cancelled.length,
      pendingCount: pending.length,
      revenue: revenue,
      avgOrder: avgOrder,
      decidedCount: decided,
      completionRate: completionRate,
      pickupCount: pickupCount,
      deliveryCount: deliveryCount,
      cashCount: cashCount,
      cardCount: cardCount,
      topItems: topItems,
      days: days,
      maxRev: maxRev,
      reviewAvg: _reviewAvg,
      reviewCount: _reviewCount,
      followers: _followers,
      qrVisits: _qrVisits,
      qrOrders: _qrOrders,
    );
    _latestSnapshot = snap;
    return snap;
  }

  Future<Uint8List> _buildPdfBytes(BuildContext context, _StatsSnapshot st) async {
    final k = widget.kitchen;
    // Poppins has no Arabic glyphs: use clean English labels in the PDF for Arabic UI.
    final ar = context.locale.languageCode == 'ar';
    String t(String key, String enFallback) => ar ? enFallback : key.tr();

    final periodLabel = switch (st.period) {
      _Period.today => t('st_period_today', 'Today'),
      _Period.week => t('st_period_week', '7 Days'),
      _Period.month => t('st_period_month', '30 Days'),
      _Period.all => t('st_period_all', 'All Time'),
    };
    final nowStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    String fmtEur(double v) => 'EUR ${v.toStringAsFixed(2)}';
    final reviewAvg = _reviewAvg;
    final reviewCount = _reviewCount;
    final followers = _followers;
    final qrVisits = _qrVisits;
    final qrOrders = _qrOrders;

    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Poppins-Bold.ttf'));
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Poppins-Regular.ttf'));

    const green = PdfColor.fromInt(0xFF173B2F);
    const cream = PdfColor.fromInt(0xFFF7F2E2);
    const paper = PdfColor.fromInt(0xFFFFFDF8);
    const line = PdfColor.fromInt(0xFFEDE3C8);
    const muted = PdfColor.fromInt(0xFF3F544B);
    const saffron = PdfColor.fromInt(0xFFF4B14C);
    final catTint = PdfColor.fromInt(k.isDiscover ? 0xFFE7EDDD : 0xFFF7E6D8);
    final catAccent = PdfColor.fromInt(k.isDiscover ? 0xFF4E7A3D : 0xFF9A4A26);
    final catLabel = k.isDiscover ? t('tab_discover', 'Discover') : t('tab_taste', 'Taste');

    final slug = (k.raw['qrSlug'] ?? '').toString().trim();
    final footerLink = slug.isNotEmpty ? ' · go.odlua.com/$slug' : '';

    pw.Widget kpiBox(String label, String value, String? sub, PdfColor accent) => pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: paper,
              borderRadius: pw.BorderRadius.circular(12),
              border: pw.Border.all(color: line),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(width: 24, height: 4, color: accent),
                pw.SizedBox(height: 8),
                pw.Text(value, style: pw.TextStyle(font: bold, fontSize: 18, color: green)),
                pw.SizedBox(height: 2),
                pw.Text(label, style: pw.TextStyle(font: bold, fontSize: 9.5, color: muted)),
                if (sub != null) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(sub, style: pw.TextStyle(font: regular, fontSize: 8.5, color: muted)),
                ],
              ],
            ),
          ),
        );

    pw.Widget splitRow(String lLabel, int lVal, String rLabel, int rVal) {
      final total = lVal + rVal;
      final lPct = total > 0 ? ((lVal / total) * 100).round() : 0;
      final rPct = total > 0 ? 100 - lPct : 0;
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('$lLabel: $lVal ($lPct%)',
                  style: pw.TextStyle(font: bold, fontSize: 9.5, color: green)),
              pw.Text('$rLabel: $rVal ($rPct%)',
                  style: pw.TextStyle(font: regular, fontSize: 9.5, color: muted)),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Container(
            height: 9,
            decoration: pw.BoxDecoration(
              color: line,
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Row(
              children: [
                if (total > 0 && lVal > 0)
                  pw.Expanded(
                    flex: lVal,
                    child: pw.Container(
                      decoration: pw.BoxDecoration(
                        color: green,
                        borderRadius: rVal == 0
                            ? pw.BorderRadius.circular(5)
                            : const pw.BorderRadius.only(
                                topLeft: pw.Radius.circular(5),
                                bottomLeft: pw.Radius.circular(5),
                              ),
                      ),
                    ),
                  ),
                if (total > 0 && rVal > 0)
                  pw.Expanded(
                    flex: rVal,
                    child: pw.Container(
                      decoration: pw.BoxDecoration(
                        color: saffron,
                        borderRadius: lVal == 0
                            ? pw.BorderRadius.circular(5)
                            : const pw.BorderRadius.only(
                                topRight: pw.Radius.circular(5),
                                bottomRight: pw.Radius.circular(5),
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (_) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Generated by Odlua$footerLink',
                  style: pw.TextStyle(font: regular, fontSize: 8.5, color: muted)),
              pw.Text(nowStr, style: pw.TextStyle(font: regular, fontSize: 8.5, color: muted)),
            ],
          ),
        ),
        build: (_) => [
          // Header banner
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              color: cream,
              borderRadius: pw.BorderRadius.circular(14),
              border: pw.Border.all(color: line),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        children: [
                          pw.Text('Odlua', style: pw.TextStyle(font: bold, fontSize: 13, color: catAccent)),
                          pw.SizedBox(width: 8),
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: pw.BoxDecoration(
                              color: catTint,
                              borderRadius: pw.BorderRadius.circular(99),
                              border: pw.Border.all(color: catAccent, width: 0.7),
                            ),
                            child: pw.Text(catLabel,
                                style: pw.TextStyle(font: bold, fontSize: 8, color: catAccent)),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(k.name, style: pw.TextStyle(font: bold, fontSize: 22, color: green)),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${t('st_title', 'Statistics')} · $periodLabel',
                        style: pw.TextStyle(font: regular, fontSize: 11, color: muted),
                      ),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(periodLabel, style: pw.TextStyle(font: bold, fontSize: 11, color: green)),
                    pw.SizedBox(height: 2),
                    pw.Text(nowStr, style: pw.TextStyle(font: regular, fontSize: 9, color: muted)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // KPI row
          pw.Row(
            children: [
              kpiBox(t('st_revenue', 'Revenue'), fmtEur(st.revenue), null, green),
              pw.SizedBox(width: 10),
              kpiBox(
                t('st_orders', 'Orders'),
                '${st.completedCount}',
                st.pendingCount > 0 ? '${st.pendingCount} ${t('ts_active', 'active').toLowerCase()}' : null,
                catAccent,
              ),
              pw.SizedBox(width: 10),
              kpiBox(t('st_avg_order', 'Avg. Order'), fmtEur(st.avgOrder), null, saffron),
              pw.SizedBox(width: 10),
              kpiBox(
                t('st_completion', 'Completed'),
                st.decidedCount > 0 ? '${st.completionRate}%' : '-',
                st.cancelledCount > 0 ? '${st.cancelledCount} ${t('st_cancelled', 'cancelled').toLowerCase()}' : null,
                const PdfColor.fromInt(0xFF3E7A1E),
              ),
            ],
          ),
          pw.SizedBox(height: 16),

          // 7-day bar chart
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: paper,
              borderRadius: pw.BorderRadius.circular(12),
              border: pw.Border.all(color: line),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(t('st_last_7_days', 'Last 7 Days'),
                    style: pw.TextStyle(font: bold, fontSize: 12, color: green)),
                pw.SizedBox(height: 12),
                pw.SizedBox(
                  height: 110,
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      for (final d in st.days)
                        pw.Expanded(
                          child: pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 6),
                            child: pw.Column(
                              mainAxisAlignment: pw.MainAxisAlignment.end,
                              children: [
                                if (d.rev > 0)
                                  pw.Text(
                                    d.rev.toStringAsFixed(0),
                                    style: pw.TextStyle(font: bold, fontSize: 8.5, color: muted),
                                  ),
                                pw.SizedBox(height: 3),
                                pw.Container(
                                  height: st.maxRev > 0 ? (72 * (d.rev / st.maxRev)).clamp(5, 72) : 5,
                                  decoration: pw.BoxDecoration(
                                    color: st.maxRev > 0 && d.rev == st.maxRev
                                        ? saffron
                                        : (d.rev > 0 ? green : line),
                                    borderRadius: pw.BorderRadius.circular(4),
                                  ),
                                ),
                                pw.SizedBox(height: 4),
                                pw.Text(
                                  '${d.label} (${d.count})',
                                  style: pw.TextStyle(font: regular, fontSize: 8.5, color: muted),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          // Order breakdown
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: paper,
              borderRadius: pw.BorderRadius.circular(12),
              border: pw.Border.all(color: line),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(t('st_breakdown', 'Order Breakdown'),
                    style: pw.TextStyle(font: bold, fontSize: 12, color: green)),
                pw.SizedBox(height: 10),
                splitRow(t('ts_pickup', 'Pickup'), st.pickupCount, t('ts_delivery', 'Delivery'), st.deliveryCount),
                pw.SizedBox(height: 10),
                splitRow(t('bo_pay_cash', 'Cash'), st.cashCount, t('bo_pay_card', 'Card'), st.cardCount),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          // Top items table
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: paper,
              borderRadius: pw.BorderRadius.circular(12),
              border: pw.Border.all(color: line),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(t('st_top_items', 'Top Items'),
                    style: pw.TextStyle(font: bold, fontSize: 12, color: green)),
                pw.SizedBox(height: 8),
                if (st.topItems.isEmpty)
                  pw.Text(t('st_no_data', 'No completed orders in this period yet.'),
                      style: pw.TextStyle(font: regular, fontSize: 9.5, color: muted))
                else
                  pw.Table(
                    border: const pw.TableBorder(
                      horizontalInside: pw.BorderSide(color: line, width: 0.7),
                    ),
                    columnWidths: const {
                      0: pw.FixedColumnWidth(28),
                      1: pw.FlexColumnWidth(3),
                      2: pw.FixedColumnWidth(54),
                      3: pw.FixedColumnWidth(84),
                    },
                    children: [
                      pw.TableRow(
                        decoration: const pw.BoxDecoration(color: cream),
                        children: [
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text('#', style: pw.TextStyle(font: bold, fontSize: 9, color: muted)),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                              k.isDiscover ? t('ts_product_name', 'Product') : t('ts_dish_name', 'Item'),
                              style: pw.TextStyle(font: bold, fontSize: 9, color: muted),
                            ),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text('Qty',
                                textAlign: pw.TextAlign.right,
                                style: pw.TextStyle(font: bold, fontSize: 9, color: muted)),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(t('st_revenue', 'Revenue'),
                                textAlign: pw.TextAlign.right,
                                style: pw.TextStyle(font: bold, fontSize: 9, color: muted)),
                          ),
                        ],
                      ),
                      for (var i = 0; i < st.topItems.take(10).length; i++)
                        pw.TableRow(
                          children: [
                            pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Text('${i + 1}', style: pw.TextStyle(font: bold, fontSize: 9.5, color: green)),
                            ),
                            pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Text(st.topItems[i].name,
                                  style: pw.TextStyle(font: regular, fontSize: 9.5, color: green)),
                            ),
                            pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Text('${st.topItems[i].qty}x',
                                  textAlign: pw.TextAlign.right,
                                  style: pw.TextStyle(font: bold, fontSize: 9.5, color: muted)),
                            ),
                            pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Text(fmtEur(st.topItems[i].rev),
                                  textAlign: pw.TextAlign.right,
                                  style: pw.TextStyle(font: bold, fontSize: 9.5, color: green)),
                            ),
                          ],
                        ),
                    ],
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          // Growth & Reach
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: paper,
              borderRadius: pw.BorderRadius.circular(12),
              border: pw.Border.all(color: line),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(t('st_growth', 'Growth & Reach'),
                    style: pw.TextStyle(font: bold, fontSize: 12, color: green)),
                pw.SizedBox(height: 10),
                pw.Row(
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        children: [
                          pw.Text(reviewCount > 0 ? reviewAvg.toStringAsFixed(1) : '-',
                              style: pw.TextStyle(font: bold, fontSize: 16, color: green)),
                          pw.Text('${t('st_reviews', 'Reviews')} ($reviewCount)',
                              style: pw.TextStyle(font: regular, fontSize: 9, color: muted)),
                        ],
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Column(
                        children: [
                          pw.Text('$followers',
                              style: pw.TextStyle(font: bold, fontSize: 16, color: green)),
                          pw.Text(t('st_followers', 'Followers'),
                              style: pw.TextStyle(font: regular, fontSize: 9, color: muted)),
                        ],
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Column(
                        children: [
                          pw.Text('$qrVisits',
                              style: pw.TextStyle(font: bold, fontSize: 16, color: green)),
                          pw.Text('${t('qr_visits', 'QR visits')} ($qrOrders ${t('qr_orders', 'orders').toLowerCase()})',
                              style: pw.TextStyle(font: regular, fontSize: 9, color: muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  String _reportFileName(_Period p) {
    final rawSlug = (widget.kitchen.raw['qrSlug'] ?? '').toString().trim();
    final safeName = (rawSlug.isNotEmpty ? rawSlug : widget.kitchen.name)
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    final date = DateFormat('yyyy-MM-dd').format(DateTime.now());
    return 'odlua-${safeName.isEmpty ? 'seller' : safeName}-stats-${p.name}-$date.pdf';
  }

  Future<void> _downloadPdf(BuildContext context, _StatsSnapshot st) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _buildPdfBytes(context, st);
      final fileName = _reportFileName(st.period);
      final savedPath = await FilePicker.saveFile(
        dialogTitle: fileName,
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        bytes: bytes,
      );
      if (savedPath != null && context.mounted) {
        boSnack(context, 'st_pdf_saved'.tr(), error: false);
      }
    } catch (e) {
      debugPrint('Stats PDF download failed: $e');
      if (context.mounted) boSnack(context, 'ts_action_failed'.tr());
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _shareOrPrintPdf(BuildContext context, _StatsSnapshot st) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _buildPdfBytes(context, st);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${_reportFileName(st.period)}');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/pdf')],
        subject: '${widget.kitchen.name} · ${'st_title'.tr()}',
      );
    } catch (e) {
      debugPrint('Stats PDF share/print failed: $e');
      if (context.mounted) boSnack(context, 'ts_action_failed'.tr());
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            TsTopBar(
              title: 'st_title'.tr(),
              subtitle: widget.kitchen.name,
              centerTitle: true,
              trailing: BoCircleButton(
                icon: _exporting ? Icons.hourglass_top_rounded : Icons.download_rounded,
                onTap: () {
                  final st = _latestSnapshot;
                  if (st != null && !_exporting) _downloadPdf(context, st);
                },
              ),
            ),
            Expanded(
              child: StreamBuilder<List<TasteOrder>>(
                stream: _ordersStream,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                    return const Center(child: CircularProgressIndicator(color: BoColors.green));
                  }
                  final allOrders = snap.data ?? const <TasteOrder>[];
                  final orders = allOrders.where((o) => _inPeriod(o.createdAt)).toList();
                  final st = _compute(context, allOrders, orders);
                  return _body(context, st);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, _StatsSnapshot st) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        // Period filter
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final p in _Period.values)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: BoChip(
                    label: 'st_period_${p.name}'.tr(),
                    selected: _period == p,
                    onTap: () => setState(() => _period = p),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // KPI grid (2×2)
        Row(children: [
          Expanded(
            child: _kpiCard(
              icon: Icons.payments_outlined,
              label: 'st_revenue'.tr(),
              value: eur(context, st.revenue),
              accent: BoColors.green,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _kpiCard(
              icon: Icons.receipt_long_outlined,
              label: 'st_orders'.tr(),
              value: '${st.completedCount}',
              sub: st.pendingCount > 0 ? '${st.pendingCount} ${'ts_active'.tr().toLowerCase()}' : null,
              accent: BoColors.terracotta,
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: _kpiCard(
              icon: Icons.shopping_bag_outlined,
              label: 'st_avg_order'.tr(),
              value: eur(context, st.avgOrder),
              accent: BoColors.sage,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _kpiCard(
              icon: Icons.check_circle_outline_rounded,
              label: 'st_completion'.tr(),
              value: st.decidedCount > 0 ? '${st.completionRate}%' : '—',
              sub: st.cancelledCount > 0 ? '${st.cancelledCount} ${'st_cancelled'.tr().toLowerCase()}' : null,
              accent: TsColors.openGreen,
            ),
          ),
        ]),
        const SizedBox(height: 12),

        // 7-day chart
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('st_last_7_days'.tr(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 14),
              SizedBox(
                height: 140,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final d in st.days)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (d.rev > 0)
                                Text(
                                  d.rev.toStringAsFixed(0),
                                  style: const TextStyle(
                                      fontSize: 10, fontWeight: FontWeight.w700, color: BoColors.muted),
                                ),
                              const SizedBox(height: 4),
                              Container(
                                height: st.maxRev > 0 ? (84 * (d.rev / st.maxRev)).clamp(6, 84) : 6,
                                decoration: BoxDecoration(
                                  color: st.maxRev > 0 && d.rev == st.maxRev
                                      ? TsColors.amber
                                      : (d.rev > 0 ? BoColors.green : BoColors.border),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                d.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w700, color: BoColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Breakdown: fulfillment & payment
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('st_breakdown'.tr(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 12),
              _splitBar(
                leftLabel: 'ts_pickup'.tr(),
                leftCount: st.pickupCount,
                rightLabel: 'ts_delivery'.tr(),
                rightCount: st.deliveryCount,
              ),
              const SizedBox(height: 14),
              _splitBar(
                leftLabel: 'bo_pay_cash'.tr(),
                leftCount: st.cashCount,
                rightLabel: 'bo_pay_card'.tr(),
                rightCount: st.cardCount,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Top items
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('st_top_items'.tr(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 10),
              if (st.topItems.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('st_no_data'.tr(), style: const TextStyle(fontSize: 13.5, color: BoColors.muted)),
                )
              else
                for (var i = 0; i < st.topItems.take(5).length; i++) ...[
                  if (i > 0) const Divider(height: 16, color: BoColors.border),
                  Row(children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == 0 ? TsColors.amber : BoColors.bg,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: BoColors.green),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        st.topItems[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: BoColors.text),
                      ),
                    ),
                    Text(
                      '${st.topItems[i].qty}×',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: BoColors.muted),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      eur(context, st.topItems[i].rev),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: BoColors.green),
                    ),
                  ]),
                ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Community & QR growth
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('st_growth'.tr(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: FutureBuilder<({double avg, int count})>(
                    future: _reviewsFuture,
                    builder: (_, s) {
                      final avg = s.data?.avg ?? 0;
                      final cnt = s.data?.count ?? 0;
                      return _miniStat(
                        icon: Icons.star_rounded,
                        iconColor: TsColors.amber,
                        value: cnt > 0 ? avg.toStringAsFixed(1) : '—',
                        label: '${'st_reviews'.tr()} ($cnt)',
                      );
                    },
                  ),
                ),
                Expanded(
                  child: FutureBuilder<int>(
                    future: _followersFuture,
                    builder: (_, s) => _miniStat(
                      icon: Icons.people_outline_rounded,
                      iconColor: BoColors.green,
                      value: '${s.data ?? 0}',
                      label: 'st_followers'.tr(),
                    ),
                  ),
                ),
                Expanded(
                  child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    stream: _qrStatsStream,
                    builder: (_, s) {
                      final d = s.data?.data() ?? {};
                      final visits = d['visits'] is Map ? (d['visits']['total'] as num?)?.toInt() ?? 0 : 0;
                      final qOrders = d['orders'] is Map ? (d['orders']['total'] as num?)?.toInt() ?? 0 : 0;
                      _qrVisits = visits;
                      _qrOrders = qOrders;
                      return _miniStat(
                        icon: Icons.qr_code_2_rounded,
                        iconColor: BoColors.terracotta,
                        value: '$visits',
                        label: '${'qr_visits'.tr()} ($qOrders ${'qr_orders'.tr().toLowerCase()})',
                      );
                    },
                  ),
                ),
              ]),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Export / Print report card
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('st_export_report'.tr(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: _exporting ? null : () => _downloadPdf(context, st),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: BoColors.green,
                          disabledBackgroundColor: BoColors.green.withValues(alpha: 0.45),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                        icon: _exporting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: BoColors.bg),
                              )
                            : const Icon(Icons.download_rounded, size: 18, color: BoColors.bg),
                        label: Text(
                          'st_download_pdf'.tr(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w800, color: BoColors.bg),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed: _exporting ? null : () => _shareOrPrintPdf(context, st),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: BoColors.green, width: 1.3),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                        icon: const Icon(Icons.print_outlined, size: 18, color: BoColors.green),
                        label: Text(
                          'st_print_share'.tr(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w800, color: BoColors.green),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _kpiCard({
    required IconData icon,
    required String label,
    required String value,
    String? sub,
    required Color accent,
  }) {
    return BoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: BoColors.text),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: BoColors.muted)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(fontSize: 11, color: BoColors.muted)),
          ],
        ],
      ),
    );
  }

  Widget _splitBar({
    required String leftLabel,
    required int leftCount,
    required String rightLabel,
    required int rightCount,
  }) {
    final total = leftCount + rightCount;
    final leftFlex = total > 0 ? leftCount : 1;
    final rightFlex = total > 0 ? rightCount : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('$leftLabel: $leftCount',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.text)),
            Text('$rightLabel: $rightCount',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.muted)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 10,
            child: Row(
              children: [
                if (leftFlex > 0)
                  Expanded(
                    flex: leftFlex,
                    child: Container(color: total > 0 ? BoColors.green : BoColors.border),
                  ),
                if (rightFlex > 0)
                  Expanded(
                    flex: rightFlex,
                    child: Container(color: total > 0 ? TsColors.amber : BoColors.border.withValues(alpha: 0.5)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _miniStat({
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return Column(
      children: [
        Icon(icon, color: iconColor, size: 22),
        const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: BoColors.text)),
        const SizedBox(height: 2),
        Text(label,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: BoColors.muted)),
      ],
    );
  }
}
