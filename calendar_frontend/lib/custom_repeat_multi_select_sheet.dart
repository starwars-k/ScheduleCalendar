import 'dart:math' as math;

import 'package:calendar_frontend/app_theme.dart';
import 'package:flutter/cupertino.dart';

Future<Set<int>?> showCustomRepeatMultiSelectSheet({
  required BuildContext context,
  required String title,
  required List<int> values,
  required List<String> labels,
  required Set<int> initialSelection,
  required int columns,
  required bool isJapanese,
}) {
  if (labels.length != values.length) {
    throw ArgumentError('Every option value must have a matching label.');
  }
  if (columns < 1) {
    throw ArgumentError.value(columns, 'columns', 'Must be greater than zero.');
  }
  if (values.toSet().length != values.length) {
    throw ArgumentError('Option values must be unique.');
  }

  return showCupertinoModalPopup<Set<int>>(
    context: context,
    builder: (context) => _CustomRepeatMultiSelectSheet(
      title: title,
      values: values,
      labels: labels,
      initialSelection: initialSelection,
      columns: columns,
      isJapanese: isJapanese,
    ),
  );
}

class _CustomRepeatMultiSelectSheet extends StatefulWidget {
  final String title;
  final List<int> values;
  final List<String> labels;
  final Set<int> initialSelection;
  final int columns;
  final bool isJapanese;

  const _CustomRepeatMultiSelectSheet({
    required this.title,
    required this.values,
    required this.labels,
    required this.initialSelection,
    required this.columns,
    required this.isJapanese,
  });

  @override
  State<_CustomRepeatMultiSelectSheet> createState() =>
      _CustomRepeatMultiSelectSheetState();
}

class _CustomRepeatMultiSelectSheetState
    extends State<_CustomRepeatMultiSelectSheet> {
  late final Set<int> _selected = Set<int>.of(widget.initialSelection);

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    final accent = palette.accent;
    final height = math.min(
      widget.values.length <= 12 ? 340.0 : 420.0,
      MediaQuery.sizeOf(context).height * 0.8,
    );

    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: SizedBox(
                  height: 56,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        widget.title,
                        style: TextStyle(
                          color: palette.text,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            onPressed: () => Navigator.pop(context),
                            child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
                          ),
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            onPressed: () => Navigator.pop(
                              context,
                              Set<int>.unmodifiable(_selected),
                            ),
                            child: Text(widget.isJapanese ? '完了' : 'Done'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: widget.values.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: widget.columns,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    mainAxisExtent: widget.columns > 4 ? 42 : 52,
                  ),
                  itemBuilder: (context, index) {
                    final value = widget.values[index];
                    final isSelected = _selected.contains(value);
                    return CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () {
                        setState(() {
                          if (isSelected) {
                            _selected.remove(value);
                          } else {
                            _selected.add(value);
                          }
                        });
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          color: isSelected ? accent : palette.secondarySurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? accent : palette.hairline,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Stack(
                          children: [
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  widget.labels[index],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isSelected
                                        ? palette.onAccent
                                        : palette.text,
                                    fontSize: widget.columns > 4 ? 14 : 15,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                            ),
                            if (isSelected)
                              Positioned(
                                top: 2,
                                right: 2,
                                child: Icon(
                                  CupertinoIcons.check_mark_circled_solid,
                                  size: 12,
                                  color: palette.onAccent,
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
