// ─────────────────────────────────────────
// Menu editor: the seller renames the menu ("Menu", "Products", ...) and
// adds, renames, reorders and removes its sections.
// Saved on the user doc: menuTitle, menuSections (ordered keys),
// menuSectionNames (key → custom name).
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';

class MenuEditorScreen extends StatefulWidget {
  final TasteKitchen kitchen;

  /// Number of items per section key, to stop removing non-empty sections.
  final Map<String, int> counts;
  const MenuEditorScreen({super.key, required this.kitchen, required this.counts});

  @override
  State<MenuEditorScreen> createState() => _MenuEditorScreenState();
}

class _MenuEditorScreenState extends State<MenuEditorScreen> {
  late final TextEditingController _title = TextEditingController(text: widget.kitchen.menuTitle);
  late final List<String> _keys = widget.kitchen.sectionsFor(widget.counts.keys, includeEmpty: true);
  late final Map<String, String> _names = {
    for (final k in _keys) k: widget.kitchen.sectionName(k),
  };
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<String?> _askName(String title, [String initial = '']) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: BoColors.bg,
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 30,
          textCapitalization: TextCapitalization.sentences,
          decoration: tsInputDecoration('ts_section_name_hint'.tr()),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text('save'.tr())),
        ],
      ),
    );
  }

  Future<void> _add() async {
    final name = await _askName('ts_add_section'.tr());
    if (name == null || name.isEmpty) return;
    final key = 'c_${DateTime.now().millisecondsSinceEpoch}';
    setState(() {
      _keys.add(key);
      _names[key] = name;
    });
  }

  Future<void> _rename(String key) async {
    final name = await _askName('ts_rename_section'.tr(), _names[key] ?? '');
    if (name == null || name.isEmpty) return;
    setState(() => _names[key] = name);
  }

  void _remove(String key) {
    if ((widget.counts[key] ?? 0) > 0) {
      boSnack(context, 'ts_section_not_empty'.tr());
      return;
    }
    if (_keys.length <= 1) return;
    setState(() {
      _keys.remove(key);
      _names.remove(key);
    });
  }

  void _move(int i, int d) {
    final j = i + d;
    if (j < 0 || j >= _keys.length) return;
    setState(() {
      final k = _keys.removeAt(i);
      _keys.insert(j, k);
    });
  }

  Future<void> _save() async {
    if (_keys.isEmpty) return;
    setState(() => _saving = true);
    try {
      final title = _title.text.trim();
      final defaultTitle = widget.kitchen.isDiscover ? 'ts_products'.tr() : 'ts_tab_menu'.tr();
      await TasteService.instance.updateMyKitchen({
        'menuTitle': title == defaultTitle ? '' : title,
        'menuSections': _keys,
        // Only names that differ from the built-in label are stored.
        'menuSectionNames': {
          for (final k in _keys)
            if ((_names[k] ?? '').isNotEmpty && _names[k] != sectionLabel(k)) k: _names[k],
        },
      });
      if (!mounted) return;
      boSnack(context, 'ts_menu_saved'.tr(), error: false);
      Navigator.pop(context);
    } catch (_) {
      if (mounted) boSnack(context, 'ts_action_failed'.tr());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: Column(
        children: [
          TsTopBar(title: 'ts_edit_menu'.tr(), close: true, centerTitle: true),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Text('ts_menu_name'.tr(),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text)),
                const SizedBox(height: 4),
                Text('ts_menu_name_sub'.tr(), style: const TextStyle(fontSize: 13, color: BoColors.muted)),
                const SizedBox(height: 8),
                TextField(
                  controller: _title,
                  maxLength: 24,
                  textCapitalization: TextCapitalization.words,
                  decoration: tsInputDecoration(widget.kitchen.isDiscover ? 'ts_products'.tr() : 'ts_tab_menu'.tr()),
                ),
                const SizedBox(height: 12),
                Text('ts_menu_sections'.tr(),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text)),
                const SizedBox(height: 8),
                for (var i = 0; i < _keys.length; i++) ...[
                  _row(i),
                  const SizedBox(height: 8),
                ],
                TsOutlineButton(label: 'ts_add_section'.tr(), icon: Icons.add_rounded, onTap: _add),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: BoPrimaryButton(label: 'save'.tr(), loading: _saving, onPressed: _saving ? null : _save),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(int i) {
    final key = _keys[i];
    final n = widget.counts[key] ?? 0;
    return BoCard(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_names[key] ?? key,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text)),
            Text('ts_n_items'.tr(args: ['$n']), style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
          ]),
        ),
        IconButton(
          tooltip: 'ts_move_up'.tr(),
          onPressed: i == 0 ? null : () => _move(i, -1),
          icon: const Icon(Icons.keyboard_arrow_up_rounded),
        ),
        IconButton(
          tooltip: 'ts_move_down'.tr(),
          onPressed: i == _keys.length - 1 ? null : () => _move(i, 1),
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
        ),
        IconButton(
          tooltip: 'ts_rename_section'.tr(),
          onPressed: () => _rename(key),
          icon: const Icon(Icons.edit_outlined, size: 20),
        ),
        IconButton(
          tooltip: 'delete'.tr(),
          onPressed: _keys.length <= 1 ? null : () => _remove(key),
          icon: const Icon(Icons.delete_outline_rounded, size: 20, color: TsColors.red),
        ),
      ]),
    );
  }
}
