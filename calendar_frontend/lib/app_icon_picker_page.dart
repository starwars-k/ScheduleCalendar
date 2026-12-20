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
  late AppIconStyle _previewStyle;

  Widget _buildIconImage(AppIconStyle style, double size) {
    return Image.asset(
      style.previewAsset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          width: size,
          height: size,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          alignment: Alignment.center,
          child: Icon(
            CupertinoIcons.app_fill,
            size: size * 0.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _previewStyle = widget.selectedStyle;
  }

  @override
  Widget build(BuildContext context) {
    final isJapanese = widget.isJapanese;
    final colorScheme = Theme.of(context).colorScheme;
    final isCurrentStyle = _previewStyle == widget.selectedStyle;

    return Scaffold(
      appBar: AppBar(title: Text(isJapanese ? 'アプリアイコン' : 'App Icon')),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              flex: 45,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                color: colorScheme.surfaceContainerLowest,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(32),
                        boxShadow: [
                          BoxShadow(
                            color: colorScheme.shadow.withValues(alpha: 0.18),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: _buildIconImage(_previewStyle, 132),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      _previewStyle.label(isJapanese),
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrentStyle
                            ? colorScheme.secondaryContainer
                            : colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        isCurrentStyle
                            ? (isJapanese ? '現在のアイコン' : 'Current icon')
                            : (isJapanese ? '選択中・未保存' : 'Selected · Not saved'),
                        style: TextStyle(
                          color: isCurrentStyle
                              ? colorScheme.onSecondaryContainer
                              : colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isCurrentStyle) ...[
                      const SizedBox(height: 10),
                      Text(
                        isJapanese
                            ? 'Web/PWAではホーム画面から一度削除し、追加し直してください。'
                            : 'For web/PWA, remove it from Home Screen and add it again.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 55,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  children: [
                    Expanded(
                      child: GridView.builder(
                        padding: const EdgeInsets.only(bottom: 12),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 1.65,
                            ),
                        itemCount: AppIconStyle.values.length,
                        itemBuilder: (context, index) {
                          final style = AppIconStyle.values[index];
                          final isSelected = style == _previewStyle;
                          return Card(
                            margin: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: isSelected
                                  ? BorderSide(
                                      color: colorScheme.primary,
                                      width: 2,
                                    )
                                  : BorderSide.none,
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () =>
                                  setState(() => _previewStyle = style),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: _buildIconImage(style, 52),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            style.label(isJapanese),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            style == widget.selectedStyle
                                                ? (isJapanese
                                                      ? '現在'
                                                      : 'Current')
                                                : (isJapanese
                                                      ? 'タップしてプレビュー'
                                                      : 'Tap to preview'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color:
                                                      colorScheme.onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      isSelected
                                          ? CupertinoIcons
                                                .checkmark_circle_fill
                                          : CupertinoIcons.circle,
                                      size: 20,
                                      color: isSelected
                                          ? colorScheme.primary
                                          : colorScheme.outline,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () =>
                            Navigator.pop(context, _previewStyle),
                        child: Text(
                          isJapanese ? 'アイコンを保存' : 'Save Icon',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
