import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'app_theme.dart';
import 'event_type_service.dart';
import 'input_limits.dart';

class CalendarSettingsPage extends StatefulWidget {
  final String backendBaseUrl;
  final String authToken;
  final String username;
  final bool isJapanese;
  final http.Client? httpClient;

  const CalendarSettingsPage({
    super.key,
    required this.backendBaseUrl,
    required this.authToken,
    required this.username,
    required this.isJapanese,
    this.httpClient,
  });

  @override
  State<CalendarSettingsPage> createState() => _CalendarSettingsPageState();
}

class _CalendarSettingsPageState extends State<CalendarSettingsPage> {
  @override
  void initState() {
    super.initState();
    EventTypeService.instance.addListener(_changed);
  }

  @override
  void dispose() {
    EventTypeService.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  bool _locked(UserEventTypeItem item) =>
      item.typeKey == 'Task' || item.typeKey == 'Job' || item.typeKey == 'Birthday';

  String _permission(UserEventTypeItem item) {
    if (_locked(item)) return widget.isJapanese ? '色のみ変更可' : 'Color only';
    return widget.isJapanese ? '名称・色変更可' : 'Editable';
  }

  Color _hex(String hex) => Color(int.parse(hex.substring(1), radix: 16) + 0xFF000000);

  Future<void> _openAddEditor() async {
    final usedColorCount = EventTypeService.instance.items
        .map((item) => item.colorHex.toUpperCase())
        .toSet()
        .length;
    if (usedColorCount >= kEventTypePresetColors.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isJapanese ? '選択できる色がありません。' : 'No available colors left.')),
      );
      return;
    }
    await _showEditor();
  }

  Future<void> _showEditor({UserEventTypeItem? item}) async {
    final isAdd = item == null;
    final nameController = TextEditingController(text: item?.name ?? '');
    final usedColors = EventTypeService.instance.items
        .where((t) => item == null || t.id != item.id)
        .map((t) => t.colorHex.toUpperCase())
        .toSet();
    String selectedColor = item?.colorHex ??
        kEventTypePresetColors.firstWhere(
          (colorHex) => !usedColors.contains(colorHex.toUpperCase()),
          orElse: () => kEventTypePresetColors.first,
        );
    final formKey = GlobalKey<FormState>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final palette = AppThemePalette.of(sheetContext);
        return StatefulBuilder(builder: (context, setSheetState) {
          final canEditName = item == null || !_locked(item);
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: Container(
              constraints: const BoxConstraints(maxHeight: 620),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(color: CupertinoColors.systemGrey3, borderRadius: BorderRadius.circular(2))),
                      Text(isAdd
                          ? (widget.isJapanese ? 'イベントタイプを追加' : 'Add Event Type')
                          : (widget.isJapanese ? 'イベントタイプを編集' : 'Edit Event Type'),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: nameController,
                        enabled: canEditName,
                        inputFormatters: [
                          CodePointLengthFormatter(eventTypeNameMaxLength),
                          const SafeTextInputFormatter(),
                        ],
                        decoration: InputDecoration(
                          labelText: widget.isJapanese ? '名前' : 'Name',
                          border: const OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (isAdd || canEditName) {
                            final text = sanitizeInputText(value ?? '');
                            if (text.isEmpty) return widget.isJapanese ? '名前を入力してください。' : 'Name is required.';
                            if (text.runes.length > eventTypeNameMaxLength) return widget.isJapanese ? '32文字以内で入力してください。' : 'Maximum 32 characters.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: kEventTypePresetColors.length,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 6, mainAxisSpacing: 10, crossAxisSpacing: 10),
                        itemBuilder: (_, index) {
                          final colorHex = kEventTypePresetColors[index];
                          final isUsed = usedColors.contains(colorHex.toUpperCase());
                          final selected = selectedColor.toUpperCase() == colorHex.toUpperCase();
                          return GestureDetector(
                            onTap: isUsed ? null : () => setSheetState(() => selectedColor = colorHex),
                            child: Opacity(
                              opacity: isUsed ? 0.28 : 1.0,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: _hex(colorHex),
                                  shape: BoxShape.circle,
                                  border: selected ? Border.all(color: palette.text, width: 3) : null,
                                ),
                                child: isUsed
                                    ? const Icon(CupertinoIcons.nosign, color: Colors.white, size: 18)
                                    : selected
                                        ? const Icon(CupertinoIcons.check_mark, color: Colors.white, size: 20)
                                        : null,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 20),
                      CupertinoButton.filled(
                        onPressed: () async {
                          if (!formKey.currentState!.validate()) return;
                          String? error;
                          if (isAdd) {
                            error = await EventTypeService.instance.addType(
                              backendBaseUrl: widget.backendBaseUrl,
                              authToken: widget.authToken,
                              username: widget.username,
                              name: sanitizeInputText(nameController.text),
                              colorHex: selectedColor,
                              client: widget.httpClient,
                            );
                          } else {
                            error = await EventTypeService.instance.updateType(
                              backendBaseUrl: widget.backendBaseUrl,
                              authToken: widget.authToken,
                              username: widget.username,
                              item: item,
                              name: canEditName ? sanitizeInputText(nameController.text) : null,
                              colorHex: selectedColor,
                              client: widget.httpClient,
                            );
                          }
                          if (!mounted) return;
                          if (error != null) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
                          } else {
                            Navigator.of(sheetContext).pop();
                          }
                        },
                        child: Text(widget.isJapanese ? '保存' : 'Save'),
                      ),
                      if (!isAdd && item.canDelete) ...[
                        const SizedBox(height: 10),
                        CupertinoButton(
                          onPressed: () async {
                            final confirmed = await showCupertinoDialog<bool>(
                              context: context,
                              builder: (_) => CupertinoAlertDialog(
                                title: Text(widget.isJapanese ? '削除しますか？' : 'Delete event type?'),
                                actions: [
                                  CupertinoDialogAction(onPressed: () => Navigator.pop(context, false), child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel')),
                                  CupertinoDialogAction(isDestructiveAction: true, onPressed: () => Navigator.pop(context, true), child: Text(widget.isJapanese ? '削除' : 'Delete')),
                                ],
                              ),
                            );
                            if (confirmed != true) return;
                            final error = await EventTypeService.instance.deleteType(
                              backendBaseUrl: widget.backendBaseUrl,
                              authToken: widget.authToken,
                              username: widget.username,
                              item: item,
                              client: widget.httpClient,
                            );
                            if (!mounted) return;
                            if (error != null) {
                              showCupertinoDialog<void>(
                                context: context,
                                builder: (_) => CupertinoAlertDialog(
                                  title: Text(widget.isJapanese ? '削除できません' : 'Cannot Delete'),
                                  content: Text(error),
                                  actions: [CupertinoDialogAction(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
                                ),
                              );
                            } else {
                              Navigator.of(sheetContext).pop();
                            }
                          },
                          child: Text(widget.isJapanese ? '削除' : 'Delete', style: const TextStyle(color: CupertinoColors.destructiveRed)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        });
      },
    );
    nameController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    final items = EventTypeService.instance.items;
    return Scaffold(
      backgroundColor: palette.groupedBackground,
      appBar: CupertinoNavigationBar(
        middle: Text(widget.isJapanese ? 'カレンダー' : 'Calendar'),
        backgroundColor: palette.groupedBackground,
        automaticallyImplyLeading: false,
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).maybePop(),
          child: Icon(CupertinoIcons.back, color: palette.accent),
        ),
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(widget.isJapanese ? 'イベントタイプ' : 'Event Types',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.secondaryText)),
                ),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minSize: 28,
                  onPressed: _openAddEditor,
                  child: Text(
                    widget.isJapanese ? '+ 追加' : '+ Add',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: palette.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: Column(
              children: [
                for (final item in items) ...[
                  ListTile(
                    leading: Container(width: 18, height: 18, decoration: BoxDecoration(color: _hex(item.colorHex), shape: BoxShape.circle)),
                    title: Text(EventTypeService.instance.labelFor(item.name, widget.isJapanese)),
                    subtitle: Text(_permission(item), style: TextStyle(color: palette.secondaryText, fontSize: 12)),
                    trailing: const Icon(CupertinoIcons.chevron_forward, size: 16),
                    onTap: () => _showEditor(item: item),
                  ),
                  const Divider(height: 1, indent: 54),
                ],
                ListTile(
                  leading: const Icon(CupertinoIcons.circle_fill, color: CupertinoColors.systemGrey, size: 18),
                  title: Text(widget.isJapanese ? '祝日・行事' : 'Holidays & Seasonal'),
                  subtitle: Text(widget.isJapanese ? '変更不可' : 'Read-only', style: TextStyle(color: palette.secondaryText, fontSize: 12)),
                  trailing: const Icon(CupertinoIcons.lock_fill, size: 16),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text(widget.isJapanese ? '初期設定' : 'Reset',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.secondaryText)),
          ),
          Container(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: ListTile(
              title: Text(widget.isJapanese ? '初期設定に戻す' : 'Reset to Defaults'),
              onTap: () async {
                if (EventTypeService.instance.isAtDefaultState) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(widget.isJapanese ? 'すでに初期設定の状態です。' : 'Already at default settings.')),
                  );
                  return;
                }
                final confirmed = await showCupertinoDialog<bool>(
                  context: context,
                  builder: (_) => CupertinoAlertDialog(
                    title: Text(widget.isJapanese ? '初期設定に戻しますか？' : 'Reset to Defaults?'),
                    content: Text(widget.isJapanese
                        ? 'カスタムイベントタイプは削除され、予定は個人になります。デフォルトのタイプと色が復元されます。'
                        : 'Custom event types will be deleted, their events will become Personal, and default types and colors will be restored.'),
                    actions: [
                      CupertinoDialogAction(onPressed: () => Navigator.pop(context, false), child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel')),
                      CupertinoDialogAction(isDestructiveAction: true, onPressed: () => Navigator.pop(context, true), child: Text(widget.isJapanese ? 'リセット' : 'Reset')),
                    ],
                  ),
                );
                if (confirmed == true) {
                  final error = await EventTypeService.instance.resetToDefaults(
                    backendBaseUrl: widget.backendBaseUrl,
                    authToken: widget.authToken,
                    username: widget.username,
                    client: widget.httpClient,
                  );
                  if (!mounted) return;
                  if (error != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
