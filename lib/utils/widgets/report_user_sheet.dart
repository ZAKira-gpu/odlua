// ─────────────────────────────────────────
// Widget: ReportUserSheet
// Description: In-app report flow (no email client). Lets the user pick a
//              reason, add optional details and optionally block, then saves
//              the report to Firestore via ModerationService.
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/utils/services/moderation_service.dart';

class ReportUserResult {
  final bool reported;
  final bool blocked;
  const ReportUserResult({required this.reported, required this.blocked});
}

/// Shows the in-app report sheet. Returns null when cancelled.
///
/// [onBlock] is called when the user ticks "also block"; it should perform the
/// block (e.g. chat controller block) and return whether it succeeded.
Future<ReportUserResult?> showReportUserSheet(
  BuildContext context, {
  required String userId,
  required String userName,
  String? chatId,
  String source = 'chat',
  Future<bool> Function()? onBlock,
}) {
  return showModalBottomSheet<ReportUserResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    // Keep the sheet a comfortable width on tablets / landscape.
    constraints: const BoxConstraints(maxWidth: 560),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ReportUserSheet(
      userId: userId,
      userName: userName,
      chatId: chatId,
      source: source,
      onBlock: onBlock,
    ),
  );
}

class _ReportUserSheet extends StatefulWidget {
  final String userId;
  final String userName;
  final String? chatId;
  final String source;
  final Future<bool> Function()? onBlock;

  const _ReportUserSheet({
    required this.userId,
    required this.userName,
    required this.chatId,
    required this.source,
    required this.onBlock,
  });

  @override
  State<_ReportUserSheet> createState() => _ReportUserSheetState();
}

class _ReportUserSheetState extends State<_ReportUserSheet> {
  static const _reasonCodes = [
    'harassment',
    'inappropriate',
    'spam',
    'scam',
    'offensive',
    'wrong_info',
    'other',
  ];

  String? _reasonCode;
  bool _alsoBlock = false;
  bool _submitting = false;
  String? _error;
  final _detailsController = TextEditingController();

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  String _label(String code) => 'report_flow.reason_$code'.tr();

  Future<void> _submit() async {
    if (_reasonCode == null) {
      setState(() => _error = 'report_flow.pick_reason'.tr());
      return;
    }
    if (_reasonCode == 'other' && _detailsController.text.trim().isEmpty) {
      setState(() => _error = 'report_flow.details_required'.tr());
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });

    bool blocked = false;
    if (_alsoBlock && widget.onBlock != null) {
      try {
        blocked = await widget.onBlock!();
      } catch (_) {
        blocked = false;
      }
    }

    final ok = await ModerationService.instance.reportUser(
      userId: widget.userId,
      userName: widget.userName,
      chatId: widget.chatId,
      reason: _label(_reasonCode!),
      reasonCode: _reasonCode,
      details: _detailsController.text,
      alsoBlocked: blocked,
      source: widget.source,
    );

    if (!mounted) return;
    if (ok) {
      Navigator.pop(
          context, ReportUserResult(reported: true, blocked: blocked));
    } else {
      setState(() {
        _submitting = false;
        _error = 'moderation.report_failed'.tr();
      });
    }
  }

  Widget _buildButtons({required bool stacked}) {
    final cancel = OutlinedButton(
      onPressed: _submitting ? null : () => Navigator.pop(context),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Text('cancel'.tr(), textAlign: TextAlign.center),
    );
    final submit = ElevatedButton(
      onPressed: _submitting ? null : _submit,
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: _submitting
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            )
          : Text('report_flow.submit'.tr(), textAlign: TextAlign.center),
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [submit, const SizedBox(height: 10), cancel],
      );
    }
    return Row(
      children: [
        Expanded(child: cancel),
        const SizedBox(width: 12),
        Expanded(child: submit),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final width = media.size.width;
    final textScale = media.textScaler.scale(1);
    final compact = width < 360;
    // Stack the buttons on narrow screens or with large accessibility text.
    final stackButtons = width < 340 || textScale > 1.3;
    final hPad = compact ? 14.0 : 20.0;
    final keyboardOpen = bottomInset > 0;
    // Never taller than 90% of the visible area (keyboard excluded).
    final maxHeight = (media.size.height - bottomInset) * 0.9;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding:
              EdgeInsets.fromLTRB(hPad, 12, hPad, 20 + media.padding.bottom),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(Icons.flag_rounded, color: Colors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'report_flow.title'.tr(args: [widget.userName]),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: compact ? 16 : 18,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'report_flow.subtitle'.tr(),
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _reasonCodes.map((code) {
                  return ChoiceChip(
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    visualDensity: compact
                        ? VisualDensity.compact
                        : VisualDensity.standard,
                    label: ConstrainedBox(
                      constraints:
                          BoxConstraints(maxWidth: width - hPad * 2 - 48),
                      child: Text(
                        _label(code),
                        softWrap: true,
                        style: TextStyle(fontSize: compact ? 12 : 13),
                      ),
                    ),
                    selected: _reasonCode == code,
                    selectedColor: Colors.orange.shade100,
                    onSelected: _submitting
                        ? null
                        : (_) => setState(() {
                              _reasonCode = code;
                              _error = null;
                            }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _detailsController,
                enabled: !_submitting,
                minLines: keyboardOpen || compact ? 2 : 3,
                maxLines: keyboardOpen ? 3 : 5,
                maxLength: 500,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: 'report_flow.details_hint'.tr(),
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              if (widget.onBlock != null)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _alsoBlock,
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _alsoBlock = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  visualDensity: VisualDensity.compact,
                  title: Text(
                    'report_flow.also_block'.tr(args: [widget.userName]),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 12),
              _buildButtons(stacked: stackButtons),
            ],
          ),
        ),
      ),
    );
  }
}
