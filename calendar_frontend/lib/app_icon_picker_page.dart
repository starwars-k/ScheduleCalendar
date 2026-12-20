import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:calendar_frontend/app_icon_service.dart';

class AppIconPickerPage extends StatefulWidget {
  final AppIconStyle selectedStyle;
  final bool isJapanese;

  const AppIconPickerPage({
    super.key,
    required this.selectedStyle,
    required this.isJapanese,
  });

  @override
  State<AppIconPickerPage> createState() => _AppIconPickerPageState();
}

class _AppIconPickerPageState extends State<AppIconPickerPage> {
  late AppIconStyle _selectedStyle;

  @override
  void initState() {
    super.initState();
    _selectedStyle = widget.selectedStyle;
  }

  @override
  Widget build(BuildContext context) {
    final isJapanese = widget.isJapanese;
    return Scaffold(
      appBar: AppBar(title: Text(isJapanese ? 'アプリアイコン' : 'App Icon')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          for (final style in AppIconStyle.values)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset(
                    style.previewAsset,
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                  ),
                ),
                title: Text(style.label(isJapanese)),
                trailing: Icon(
                  style == _selectedStyle
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.circle,
                  color: style == _selectedStyle
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outline,
                ),
                onTap: () => setState(() => _selectedStyle = style),
              ),
            ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              isJapanese
                  ? 'Web/PWAのアイコンを反映するには、現在のホーム画面アイコンを削除し、ブラウザのメニューから「ホーム画面に追加」をもう一度行ってください。'
                  : 'To update a web/PWA icon, remove its current home screen icon, then use "Add to Home Screen" from your browser again.',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context, _selectedStyle),
            child: Text(isJapanese ? 'アイコンを保存' : 'Save Icon'),
          ),
        ],
      ),
    );
  }
}
