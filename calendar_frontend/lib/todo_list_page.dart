import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:calendar_frontend/todo_model.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/input_limits.dart';
import 'package:calendar_frontend/inline_calendar_date_picker.dart';
import 'package:calendar_frontend/trial_mode_service.dart';
import 'package:calendar_frontend/main.dart' as app;
import 'package:calendar_frontend/backend_availability_service.dart';

class _PullDownRefresh extends StatefulWidget {
  final Widget child;
  final Future<void> Function() onRefresh;

  const _PullDownRefresh({required this.child, required this.onRefresh});

  @override
  State<_PullDownRefresh> createState() => _PullDownRefreshState();
}

class _PullDownRefreshState extends State<_PullDownRefresh> {
  bool _isRefreshing = false;

  void _handleNotification(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification ||
        notification.metrics.axis != Axis.vertical ||
        _isRefreshing ||
        notification.metrics.pixels > -56) {
      return;
    }
    _isRefreshing = true;
    app.globalLoading.value = true;
    () async {
      try {
        await widget.onRefresh();
      } finally {
        app.globalLoading.value = false;
        if (mounted) {
          setState(() => _isRefreshing = false);
        } else {
          _isRefreshing = false;
        }
      }
    }();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        _handleNotification(notification);
        return false;
      },
      child: widget.child,
    );
  }
}

class TodoListPage extends StatefulWidget {
  final String backendBaseUrl;
  final String authToken;
  final String defaultTimezone;
  final Future<void> Function() onTodoChanged;
  final void Function(TodoItem todo)? onTodoCompletionToggled;
  final void Function(TodoItem todo)? onTodoDeleted;
  final void Function(TodoItem todo)? onTodoRestored;
  final bool isJapanese;

  const TodoListPage({
    super.key,
    required this.backendBaseUrl,
    required this.authToken,
    required this.defaultTimezone,
    required this.onTodoChanged,
    this.onTodoCompletionToggled,
    this.onTodoDeleted,
    this.onTodoRestored,
    this.isJapanese = false,
  });

  @override
  State<TodoListPage> createState() => _TodoListPageState();
}

class _TodoListPageState extends State<TodoListPage> {
  AppThemePalette get _palette => AppThemePalette.of(context);

  List<TodoItem> _todos = [];
  bool _isLoading = false;
  String _filter = 'Active';
  String _sortBy = 'Due Date';

  final List<String> _categories = [
    'Task',
    'Job',
    'Class',
    'Birthday',
    'Personal',
  ];
  final List<String> _priorities = ['HIGH', 'MEDIUM', 'LOW'];

  Map<String, String> _headers({bool json = false}) {
    final headers = <String, String>{
      'Authorization': 'Bearer ${widget.authToken}',
      'Accept-Language': widget.isJapanese ? 'ja' : 'en',
    };
    if (json) {
      headers['Content-Type'] = 'application/json';
    }
    return headers;
  }

  @override
  void initState() {
    super.initState();
    _fetchTodos();
  }

  @override
  void didUpdateWidget(covariant TodoListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isJapanese != widget.isJapanese) {
      _fetchTodos();
    }
  }

  Future<void> _fetchTodos({bool showLoading = true}) async {
    if (TrialModeService().isTrialMode) {
      if (!mounted) return;
      setState(() {
        _todos = List<TodoItem>.from(TrialModeService().todos);
        _isLoading = false;
      });
      return;
    }
    if (showLoading) setState(() => _isLoading = true);
    try {
      final response = await BackendHttpClient.get(
        Uri.parse('${widget.backendBaseUrl}/api/todos'),
        headers: _headers(),
      );
      if (response.statusCode == 200 && mounted) {
        final List<dynamic> data = jsonDecode(response.body);
        setState(() {
          _todos = data.map((item) => TodoItem.fromJson(item)).toList();
        });
      } else if (response.statusCode != 200) {
        _showMessage(
          'Could not load To-Dos (${response.statusCode})',
          'タスクを読み込めませんでした (${response.statusCode})',
        );
      }
    } catch (e) {
      debugPrint('Error fetching todos: $e');
      _showMessage('Network error loading To-Dos', '通信エラーでタスクを読み込めませんでした');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshTodos() async {
    await _fetchTodos(showLoading: false);
  }

  void _showMessage(String english, String japanese, {SnackBarAction? action}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.removeCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 100),
        content: Text(widget.isJapanese ? japanese : english),
        action: action,
      ),
    );
  }

  String _categoryLabel(String category) {
    if (!widget.isJapanese) return category;
    switch (category) {
      case 'Task':
        return 'タスク';
      case 'Job':
        return '仕事';
      case 'Class':
        return '授業';
      case 'Birthday':
        return '誕生日';
      case 'Personal':
        return '個人';
      default:
        return category;
    }
  }

  String _priorityLabel(String priority) {
    if (!widget.isJapanese) return priority;
    switch (priority) {
      case 'HIGH':
        return '高';
      case 'MEDIUM':
        return '中';
      case 'LOW':
        return '低';
      default:
        return priority;
    }
  }

  String _notificationLabel(int minutes) {
    if (minutes == 0) {
      return widget.isJapanese ? '期限時刻' : 'At due time';
    }
    if (minutes < 60) {
      return widget.isJapanese ? '$minutes分前' : '$minutes min before';
    }
    if (minutes % 1440 == 0) {
      final days = minutes ~/ 1440;
      return widget.isJapanese
          ? '$days日前'
          : '$days day${days == 1 ? '' : 's'} before';
    }
    if (minutes % 60 == 0) {
      final hours = minutes ~/ 60;
      return widget.isJapanese
          ? '$hours時間前'
          : '$hours hour${hours == 1 ? '' : 's'} before';
    }
    return widget.isJapanese ? '$minutes分前' : '$minutes min before';
  }

  Future<void> _toggleComplete(TodoItem todo) async {
    if (todo.id == null) return;
    final bool nextComplete = !todo.isComplete;
    final int idx = _todos.indexWhere((t) => t.id == todo.id);
    final TodoItem? prevTodo = idx != -1 ? _todos[idx] : null;
    var updatedTodo = TodoItem(
      id: todo.id,
      title: todo.title,
      description: todo.description,
      category: todo.category,
      priority: todo.priority,
      isFavorite: todo.isFavorite,
      isComplete: nextComplete,
      setDue: todo.setDue,
      dueTimeOn: todo.dueTimeOn,
      dueDate: todo.dueDate,
      dueTime: todo.dueTime,
      reminder: todo.reminder,
      timezone: todo.timezone,
      linkedEventId: todo.linkedEventId,
    );
    if (idx != -1) {
      setState(() {
        _todos[idx] = updatedTodo;
      });
    }
    widget.onTodoCompletionToggled?.call(updatedTodo);
    if (nextComplete && mounted) {
      _showMessage(
        'Todo Complete',
        'タスクを完了しました',
        action: SnackBarAction(
          label: widget.isJapanese ? '取り消す' : 'Cancel',
          onPressed: () {
            unawaited(_undoCompletion(updatedTodo));
          },
        ),
      );
    }
    if (TrialModeService().isTrialMode) {
      TrialModeService().updateTodo(updatedTodo);
      await widget.onTodoChanged();
      return;
    }
    try {
      http.Response response = await BackendHttpClient.put(
        Uri.parse('${widget.backendBaseUrl}/api/todos/${todo.id}/toggle'),
        headers: _headers(),
      );
      if (response.statusCode != 200) {
        final fallbackPayload = updatedTodo.toJson();
        response = await BackendHttpClient.put(
          Uri.parse('${widget.backendBaseUrl}/api/todos/${todo.id}'),
          headers: _headers(json: true),
          body: jsonEncode(fallbackPayload),
        );
      }
      if (response.statusCode == 200) {
        if (response.body.isNotEmpty && mounted) {
          updatedTodo = TodoItem.fromJson(
            jsonDecode(response.body) as Map<String, dynamic>,
          );
          final currentIdx = _todos.indexWhere((t) => t.id == todo.id);
          if (currentIdx != -1) {
            setState(() => _todos[currentIdx] = updatedTodo);
          }
          widget.onTodoCompletionToggled?.call(updatedTodo);
        }
      } else {
        if (prevTodo != null && mounted) {
          final rollbackIdx = _todos.indexWhere((t) => t.id == todo.id);
          if (rollbackIdx != -1) {
            setState(() => _todos[rollbackIdx] = prevTodo);
          }
          widget.onTodoCompletionToggled?.call(prevTodo);
        }
        if (mounted) {
          _showMessage(
            'Could not update task (${response.statusCode})',
            'タスクを更新できませんでした (${response.statusCode})',
          );
        }
      }
    } catch (e) {
      debugPrint('Error toggling todo complete: $e');
      if (prevTodo != null && mounted) {
        final rollbackIdx = _todos.indexWhere((t) => t.id == todo.id);
        if (rollbackIdx != -1) {
          setState(() => _todos[rollbackIdx] = prevTodo);
        }
        widget.onTodoCompletionToggled?.call(prevTodo);
      }
      if (mounted) {
        _showMessage('Network error updating task', '通信エラーでタスクを更新できませんでした');
      }
    }
  }

  Future<void> _undoCompletion(TodoItem todo) async {
    final int idx = _todos.indexWhere((item) => item.id == todo.id);
    if (idx == -1 || !_todos[idx].isComplete) return;
    await _toggleComplete(_todos[idx]);
  }

  Future<void> _toggleFavorite(TodoItem todo) async {
    if (todo.id == null) return;
    if (TrialModeService().isTrialMode) {
      final toggled = TodoItem(
        id: todo.id,
        title: todo.title,
        description: todo.description,
        category: todo.category,
        priority: todo.priority,
        isFavorite: !todo.isFavorite,
        isComplete: todo.isComplete,
        setDue: todo.setDue,
        dueTimeOn: todo.dueTimeOn,
        dueDate: todo.dueDate,
        dueTime: todo.dueTime,
        reminder: todo.reminder,
        timezone: todo.timezone,
        linkedEventId: todo.linkedEventId,
      );
      TrialModeService().updateTodo(toggled);
      await _fetchTodos();
      return;
    }
    try {
      final response = await BackendHttpClient.put(
        Uri.parse('${widget.backendBaseUrl}/api/todos/${todo.id}/favorite'),
        headers: _headers(),
      );
      if (response.statusCode == 200) {
        await _fetchTodos();
      } else {
        _showMessage(
          'Could not update favorite (${response.statusCode})',
          'お気に入りを更新できませんでした (${response.statusCode})',
        );
      }
    } catch (e) {
      debugPrint('Error toggling todo favorite: $e');
      _showMessage('Could not update favorite', 'お気に入りを更新できませんでした');
    }
  }

  Future<void> _deleteTodo(TodoItem todo) async {
    if (todo.id == null) return;
    final bool? confirmed = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(widget.isJapanese ? 'タスクを削除' : 'Delete To-Do'),
        message: Text(
          widget.isJapanese
              ? '「${todo.title}」を削除してもよろしいですか？'
              : 'Are you sure you want to delete "${todo.title}"?',
        ),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(widget.isJapanese ? 'タスクを削除' : 'Delete To-Do'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
        ),
      ),
    );
    if (confirmed != true) return;
    final int removeIdx = _todos.indexWhere((t) => t.id == todo.id);
    final TodoItem? removedTodo = removeIdx != -1 ? _todos[removeIdx] : null;
    if (removeIdx != -1) {
      setState(() {
        _todos.removeAt(removeIdx);
      });
    }
    widget.onTodoDeleted?.call(todo);
    _showMessage('Todo deleted', 'タスクを削除しました');
    if (TrialModeService().isTrialMode) {
      TrialModeService().deleteTodo(todo.id!);
      await widget.onTodoChanged();
      return;
    }
    try {
      final response = await BackendHttpClient.delete(
        Uri.parse('${widget.backendBaseUrl}/api/todos/${todo.id}'),
        headers: _headers(),
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        return;
      }
      if (removedTodo != null && mounted) {
        setState(() {
          _todos.insert(removeIdx.clamp(0, _todos.length), removedTodo);
        });
        widget.onTodoRestored?.call(removedTodo);
      }
      if (mounted) {
        _showMessage(
          'Failed to delete To-Do (${response.statusCode})',
          'タスクを削除できませんでした (${response.statusCode})',
        );
      }
    } catch (e) {
      debugPrint('Error deleting todo: $e');
      if (removedTodo != null && mounted) {
        setState(() {
          _todos.insert(removeIdx.clamp(0, _todos.length), removedTodo);
        });
        widget.onTodoRestored?.call(removedTodo);
      }
      _showMessage('Network error deleting To-Do', '通信エラーでタスクを削除できませんでした');
    }
  }

  List<TodoItem> get _filteredTodos {
    final todos = switch (_filter) {
      'Active' => _todos.where((t) => !t.isComplete).toList(),
      'Favorite' => _todos.where((t) => t.isFavorite).toList(),
      'Completed' => _todos.where((t) => t.isComplete).toList(),
      _ => _todos.where((t) => !t.isComplete).toList(),
    };
    todos.sort((a, b) {
      if (_sortBy == 'Title (A-Z)') {
        final titleComparison = a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        );
        if (titleComparison != 0) return titleComparison;
      }
      if (_sortBy == 'Due Date') {
        final now = DateUtils.dateOnly(DateTime.now());
        final tomorrow = now.add(const Duration(days: 1));
        int priority(TodoItem todo) {
          if (!todo.setDue) return 3;
          final day = DateUtils.dateOnly(todo.dueDate);
          if (day == now) return 0;
          if (day == tomorrow) return 1;
          return 2;
        }
        final priorityComparison = priority(a).compareTo(priority(b));
        if (priorityComparison != 0) return priorityComparison;
        if (a.setDue && b.setDue) {
          final aDate = DateUtils.dateOnly(a.dueDate);
          final bDate = DateUtils.dateOnly(b.dueDate);
          final dateComparison = aDate.compareTo(bDate);
          if (dateComparison != 0) return dateComparison;
        }
      } else {
        final dateComparison = a.dueDate.compareTo(b.dueDate);
        if (dateComparison != 0) return dateComparison;
      }
      final timeComparison = (a.dueTime ?? '').compareTo(b.dueTime ?? '');
      return timeComparison != 0
          ? timeComparison
          : a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return todos;
  }

  Color _priorityColor(String priority) {
    switch (priority.toUpperCase()) {
      case 'HIGH':
        return Colors.redAccent;
      case 'LOW':
        return Colors.teal;
      case 'MEDIUM':
      default:
        return Colors.amber.shade800;
    }
  }

  Color _categoryColor(String category) {
    switch (category) {
      case 'Task':
        return Colors.blueAccent;
      case 'Job':
        return Colors.green;
      case 'Class':
        return Colors.orange;
      case 'Birthday':
        return Colors.pinkAccent;
      case 'Personal':
        return Colors.purpleAccent;
      default:
        return Colors.grey;
    }
  }

  Future<TimeOfDay?> showAppleHybridTimePicker({
    required BuildContext context,
    required TimeOfDay initialTime,
    bool isJa = false,
  }) async {
    final hourCtrl = TextEditingController(
      text: initialTime.hour.toString().padLeft(2, '0'),
    );
    final minuteCtrl = TextEditingController(
      text: initialTime.minute.toString().padLeft(2, '0'),
    );
    int selectedHour = initialTime.hour;
    int selectedMinute = initialTime.minute;

    final palette = AppThemePalette.of(context);
    final appleRed = palette.accent;
    final appleGroupedBg = palette.groupedBackground;

    final result = await showCupertinoDialog<TimeOfDay>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          void setMinutePreset(int minute) {
            setModalState(() {
              selectedMinute = minute;
              minuteCtrl.text = minute.toString().padLeft(2, '0');
            });
          }

          return Align(
            alignment: const Alignment(0.0, -0.25),
            child: Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: appleGroupedBg,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: _palette.text.withOpacity(0.18),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _palette.surface,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(16),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              CupertinoButton(
                                onPressed: () => Navigator.of(ctx).pop(null),
                                child: Text(
                                  isJa ? 'キャンセル' : 'Cancel',
                                  style: TextStyle(color: Color(0xFF8E8E93)),
                                ),
                              ),
                              Text(
                                isJa ? '時間を選択' : 'Select Time',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: _palette.text,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                              CupertinoButton(
                                onPressed: () {
                                  final h =
                                      (int.tryParse(hourCtrl.text) ??
                                              selectedHour)
                                          .clamp(0, 23);
                                  final m =
                                      (int.tryParse(minuteCtrl.text) ??
                                              selectedMinute)
                                          .clamp(0, 59);
                                  Navigator.of(
                                    ctx,
                                  ).pop(TimeOfDay(hour: h, minute: m));
                                },
                                child: Text(
                                  isJa ? '完了' : 'Done',
                                  style: TextStyle(
                                    color: appleRed,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 84,
                              child: CupertinoTextField(
                                controller: hourCtrl,
                                autofocus: true,
                                textAlign: TextAlign.center,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(2),
                                ],
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.bold,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                onChanged: (v) {
                                  final parsed = int.tryParse(v);
                                  if (parsed != null &&
                                      parsed >= 0 &&
                                      parsed <= 23) {
                                    selectedHour = parsed;
                                  }
                                },
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 10),
                              child: Text(
                                ':',
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.bold,
                                  color: _palette.text,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 84,
                              child: CupertinoTextField(
                                controller: minuteCtrl,
                                textAlign: TextAlign.center,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(2),
                                ],
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.bold,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                onChanged: (v) {
                                  final parsed = int.tryParse(v);
                                  if (parsed != null &&
                                      parsed >= 0 &&
                                      parsed <= 59) {
                                    selectedMinute = parsed;
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          children: [0, 15, 30, 45].map((m) {
                            final active = selectedMinute == m;
                            return CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              color: active ? appleRed : _palette.surface,
                              borderRadius: BorderRadius.circular(20),
                              onPressed: () => setMinutePreset(m),
                              child: Text(
                                ':${m.toString().padLeft(2, '0')}',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? palette.onAccent
                                      : palette.text,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    hourCtrl.dispose();
    minuteCtrl.dispose();
    return result;
  }

  Future<void> _showTodoEditor({TodoItem? existing}) async {
    final isEditing = existing != null;
    final titleCtrl = TextEditingController(
      text: isEditing ? existing.title : '',
    );
    final descCtrl = TextEditingController(
      text: isEditing ? existing.description : '',
    );
    String category = isEditing && _categories.contains(existing.category)
        ? existing.category
        : 'Task';
    String priority = isEditing && _priorities.contains(existing.priority)
        ? existing.priority
        : 'MEDIUM';
    bool isFavorite = isEditing ? existing.isFavorite : false;
    bool isComplete = isEditing ? existing.isComplete : false;
    TimeOfDay? previousDueTime;
    if (isEditing &&
        existing.dueTime != null &&
        existing.dueTime!.contains(':')) {
      final parts = existing.dueTime!.split(':');
      previousDueTime = TimeOfDay(
        hour: int.tryParse(parts[0]) ?? 18,
        minute: int.tryParse(parts[1]) ?? 0,
      );
    }
    final DateTime defaultNewDueRaw = DateTime.now().add(
      const Duration(hours: 1),
    );
    final DateTime defaultNewDue = DateTime(
      defaultNewDueRaw.year,
      defaultNewDueRaw.month,
      defaultNewDueRaw.day,
      defaultNewDueRaw.hour,
      0,
    );
    DateTime dueDate = isEditing ? existing.dueDate : defaultNewDue;
    bool setDue = isEditing ? existing.setDue : false;
    bool dueTimeOn = isEditing ? existing.dueTimeOn : false;
    TimeOfDay dueTime =
        previousDueTime ?? TimeOfDay.fromDateTime(defaultNewDue);
    bool hasUserPickedDueTime = false;
    bool notificationOn = isEditing && existing.reminder != null;
    bool duePickerOpen = false;
    bool isSaving = false;
    if (!setDue) {
      notificationOn = false;
    }
    final notificationAnchor = DateTime(
      dueDate.year,
      dueDate.month,
      dueDate.day,
      dueTimeOn ? dueTime.hour : 9,
      dueTimeOn ? dueTime.minute : 0,
    );
    int notificationMinutesBefore = isEditing && existing.reminder != null
        ? notificationAnchor.difference(existing.reminder!).inMinutes
        : 15;
    if (notificationMinutesBefore < 0) notificationMinutesBefore = 0;
    final appleRed = _palette.accent;
    final appleGroupedBg = _palette.groupedBackground;
    final appleHairline = _palette.hairline;
    final appleSecondaryLabel = _palette.secondaryText;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          Future<void> selectNotificationOffset() async {
            const options = [0, 5, 10, 15, 30, 60, 120, 180, 360, 720, 1440];
            final selectedOption = await showCupertinoModalPopup<int>(
              context: ctx,
              builder: (sheetContext) => CupertinoActionSheet(
                title: Text(
                  widget.isJapanese ? '通知タイミング' : 'Notification Time',
                ),
                actions: [
                  for (final minutes in {
                    ...options,
                    notificationMinutesBefore,
                  }.toList()..sort())
                    CupertinoActionSheetAction(
                      onPressed: () => Navigator.pop(sheetContext, minutes),
                      child: Text(_notificationLabel(minutes)),
                    ),
                  CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(sheetContext, -1),
                    child: Text(widget.isJapanese ? 'カスタム...' : 'Custom...'),
                  ),
                ],
                cancelButton: CupertinoActionSheetAction(
                  isDefaultAction: true,
                  onPressed: () => Navigator.pop(sheetContext),
                  child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
                ),
              ),
            );
            if (selectedOption == null || !ctx.mounted) return;

            var selected = selectedOption;
            if (selectedOption == -1) {
              final controller = TextEditingController();
              final entered = await showCupertinoDialog<String>(
                context: ctx,
                builder: (dialogContext) => CupertinoAlertDialog(
                  title: Text(
                    widget.isJapanese
                        ? '何分前に通知しますか？'
                        : 'Custom Notification Time',
                  ),
                  content: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: CupertinoTextField(
                      controller: controller,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      placeholder: widget.isJapanese ? '分前' : 'Minutes before',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  actions: [
                    CupertinoDialogAction(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
                    ),
                    CupertinoDialogAction(
                      onPressed: () =>
                          Navigator.pop(dialogContext, controller.text.trim()),
                      child: Text(widget.isJapanese ? '完了' : 'Done'),
                    ),
                  ],
                ),
              );
              controller.dispose();
              if (entered == null || !ctx.mounted) return;
              final parsed = int.tryParse(entered);
              if (parsed == null || parsed < 0) {
                _showMessage(
                  'Enter a whole number of minutes, zero or greater.',
                  '0以上の分数を入力してください',
                );
                return;
              }
              selected = parsed;
            }
            setModalState(() => notificationMinutesBefore = selected);
          }

          Widget buildGroupedCard(List<Widget> children) {
            return Container(
              decoration: BoxDecoration(
                color: _palette.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < children.length; i++) ...[
                    children[i],
                    if (i < children.length - 1)
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 16,
                        color: appleHairline,
                      ),
                  ],
                ],
              ),
            );
          }

          Widget buildApplePill({
            required String label,
            required bool isActive,
            required VoidCallback onTap,
          }) {
            return GestureDetector(
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isActive
                      ? appleRed.withOpacity(0.14)
                      : const Color(0xFFEFEFF4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isActive ? appleRed : _palette.secondaryText,
                  ),
                ),
              ),
            );
          }

          Future<void> saveTodo() async {
            if (isSaving) return;
            if (titleCtrl.text.trim().isEmpty ||
                !isWithinInputLimit(titleCtrl.text, todoTitleMaxLength)) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    widget.isJapanese
                        ? 'タイトルを入力してください（200文字以内）'
                        : 'Enter a title of 200 characters or fewer.',
                  ),
                ),
              );
              return;
            }
            final formattedDueTime =
                '${dueTime.hour.toString().padLeft(2, '0')}:${dueTime.minute.toString().padLeft(2, '0')}';
            final reminderAnchor = DateTime(
              dueDate.year,
              dueDate.month,
              dueDate.day,
              dueTimeOn ? dueTime.hour : 9,
              dueTimeOn ? dueTime.minute : 0,
            );
            final todoItem = TodoItem(
              id: existing?.id,
              title: sanitizeInputText(titleCtrl.text),
              description: descCtrl.text.trim(),
              category: category,
              priority: priority,
              isFavorite: isFavorite,
              isComplete: isComplete,
              setDue: setDue,
              dueTimeOn: setDue ? dueTimeOn : false,
              dueDate: dueDate,
              dueTime: (setDue && dueTimeOn) ? formattedDueTime : null,
              reminder: (setDue && notificationOn)
                  ? reminderAnchor.subtract(
                      Duration(minutes: notificationMinutesBefore),
                    )
                  : null,
              timezone: existing?.timezone ?? widget.defaultTimezone, 
              linkedEventId: existing?.linkedEventId,
            );

            if (TrialModeService().isTrialMode) {
              if (isEditing) {
                TrialModeService().updateTodo(todoItem);
                final index = _todos.indexWhere((todo) => todo.id == todoItem.id);
                if (index != -1) {
                  setState(() => _todos[index] = todoItem);
                }
              } else {
                TrialModeService().addTodo(todoItem);
              }
              if (ctx.mounted) Navigator.pop(ctx);
              await _fetchTodos();
              await widget.onTodoChanged();
              return;
            }
            final payload = todoItem.toJson();
            setModalState(() => isSaving = true);

            try {
              final response = isEditing
                  ? await BackendHttpClient.put(
                      Uri.parse(
                        '${widget.backendBaseUrl}/api/todos/${existing.id}',
                      ),
                      headers: _headers(json: true),
                      body: jsonEncode(payload),
                    )
                  : await BackendHttpClient.post(
                      Uri.parse('${widget.backendBaseUrl}/api/todos'),
                      headers: _headers(json: true),
                      body: jsonEncode(payload),
                    );
              if (response.statusCode == 200 || response.statusCode == 201) {
                if (isEditing) {
                  final index = _todos.indexWhere((todo) => todo.id == todoItem.id);
                  if (index != -1) {
                    setState(() => _todos[index] = todoItem);
                  }
                } else if (response.body.isNotEmpty) {
                  final created = TodoItem.fromJson(
                    jsonDecode(response.body) as Map<String, dynamic>,
                  );
                  if (created.id != null) {
                    final index =
                        _todos.indexWhere((todo) => todo.id == created.id);
                    if (index != -1) {
                      setState(() => _todos[index] = created);
                    } else {
                      setState(() => _todos.insert(0, created));
                    }
                  }
                }
                if (ctx.mounted) Navigator.pop(ctx);
                await _fetchTodos();
                await widget.onTodoChanged();
              } else {
                _showMessage(
                  'Could not save To-Do (${response.statusCode})',
                  'To-Doを保存できませんでした (${response.statusCode})',
                );
              }
            } catch (e) {
              debugPrint('Error saving todo: $e');
              _showMessage(
                'Network error saving To-Do',
                '通信エラーでTo-Doを保存できませんでした',
              );
            } finally {
              if (ctx.mounted) {
                setModalState(() => isSaving = false);
              }
            }
          }

          final bool canSubmit = titleCtrl.text.trim().isNotEmpty;
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: Container(
                height: MediaQuery.of(ctx).size.height * 0.9,
                color: appleGroupedBg,
                child: Column(
                  children: [
                    Container(
                      color: const Color(0xFFF9F9FB),
                      padding: const EdgeInsets.only(
                        top: 8,
                        bottom: 4,
                        left: 8,
                        right: 8,
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 36,
                            height: 5,
                            decoration: BoxDecoration(
                              color: const Color(0xFFC7C7CC),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              CupertinoButton(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                onPressed: () => Navigator.pop(ctx),
                                child: Text(
                                  widget.isJapanese ? 'キャンセル' : 'Cancel',
                                  style: TextStyle(
                                    color: appleRed,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              Text(
                                isEditing
                                    ? (widget.isJapanese
                                          ? 'タスクを編集'
                                          : 'Edit To-Do')
                                    : (widget.isJapanese
                                          ? '新規タスク'
                                          : 'New To-Do'),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CupertinoButton(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    onPressed: () => setModalState(
                                      () => isFavorite = !isFavorite,
                                    ),
                                    child: Icon(
                                      isFavorite
                                          ? CupertinoIcons.star_fill
                                          : CupertinoIcons.star,
                                      color: isFavorite
                                          ? Colors.amber
                                          : appleSecondaryLabel,
                                      size: 21,
                                    ),
                                  ),
                                  CupertinoButton(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    onPressed:
                                        (canSubmit && !isSaving) ? saveTodo : null,
                                    child: isSaving
                                        ? const CupertinoActivityIndicator(
                                            radius: 9,
                                          )
                                        : Text(
                                            isEditing
                                                ? (widget.isJapanese
                                                      ? '更新'
                                                      : 'Update')
                                                : (widget.isJapanese
                                                      ? '追加'
                                                      : 'Add'),
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: canSubmit
                                                  ? appleRed
                                                  : CupertinoColors.inactiveGray,
                                            ),
                                          ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 0.5,
                      color: Color(0xFFD1D1D6),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            buildGroupedCard([
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 4,
                                ),
                                child: TextField(
                                  controller: titleCtrl,
                                  autofocus: !isEditing,
                                  maxLength: todoTitleMaxLength,
                                  maxLengthEnforcement:
                                      MaxLengthEnforcement.enforced,
                                  inputFormatters: const [
                                    SafeTextInputFormatter(),
                                    CodePointLengthFormatter(
                                      todoTitleMaxLength,
                                    ),
                                  ],
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: _palette.text,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: widget.isJapanese
                                        ? 'タイトル'
                                        : 'Title',
                                    hintStyle: TextStyle(
                                      color: _palette.secondaryText,
                                    ),
                                    border: InputBorder.none,
                                    counterText: '',
                                  ),
                                  onChanged: (_) => setModalState(() {}),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 4,
                                ),
                                child: TextField(
                                  controller: descCtrl,
                                  maxLines: 3,
                                  minLines: 1,
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: _palette.text,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: widget.isJapanese
                                        ? 'メモ'
                                        : 'Notes',
                                    hintStyle: TextStyle(
                                      color: _palette.secondaryText,
                                    ),
                                    border: InputBorder.none,
                                  ),
                                ),
                              ),
                            ]),
                            const SizedBox(height: 16),
                            buildGroupedCard([
                              // Task Category Picker
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () async {
                                  final selected =
                                      await showCupertinoModalPopup<String>(
                                        context: ctx,
                                        builder: (sheetCtx) =>
                                            CupertinoActionSheet(
                                              title: Text(
                                                widget.isJapanese
                                                    ? 'カテゴリーを選択'
                                                    : 'Select Category',
                                              ),
                                              actions: _categories.map((c) {
                                                return CupertinoActionSheetAction(
                                                  onPressed: () => Navigator.of(
                                                    sheetCtx,
                                                  ).pop(c),
                                                  child: Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      Container(
                                                        width: 10,
                                                        height: 10,
                                                        decoration:
                                                            BoxDecoration(
                                                              color:
                                                                  _categoryColor(
                                                                    c,
                                                                  ),
                                                              shape: BoxShape
                                                                  .circle,
                                                            ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Text(_categoryLabel(c)),
                                                      if (category == c) ...[
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Icon(
                                                          CupertinoIcons
                                                              .checkmark,
                                                          size: 17,
                                                          color: appleRed,
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                );
                                              }).toList(),
                                              cancelButton:
                                                  CupertinoActionSheetAction(
                                                    isDefaultAction: true,
                                                    onPressed: () =>
                                                        Navigator.of(
                                                          sheetCtx,
                                                        ).pop(null),
                                                    child: Text(
                                                      widget.isJapanese
                                                          ? 'キャンセル'
                                                          : 'Cancel',
                                                    ),
                                                  ),
                                            ),
                                      );
                                  if (selected != null) {
                                    setModalState(() => category = selected);
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        widget.isJapanese
                                            ? 'カテゴリー'
                                            : 'Category',
                                        style: TextStyle(fontSize: 15),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 10,
                                            height: 10,
                                            decoration: BoxDecoration(
                                              color: _categoryColor(category),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            _categoryLabel(category),
                                            style: TextStyle(
                                              fontSize: 15,
                                              color: appleSecondaryLabel,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Icon(
                                            CupertinoIcons
                                                .chevron_up_chevron_down,
                                            size: 16,
                                            color: appleSecondaryLabel,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              // Task Priority Picker
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () async {
                                  final selected =
                                      await showCupertinoModalPopup<String>(
                                        context: ctx,
                                        builder: (sheetCtx) =>
                                            CupertinoActionSheet(
                                              title: Text(
                                                widget.isJapanese
                                                    ? '優先度を選択'
                                                    : 'Select Priority',
                                              ),
                                              actions: _priorities.map((p) {
                                                return CupertinoActionSheetAction(
                                                  onPressed: () => Navigator.of(
                                                    sheetCtx,
                                                  ).pop(p),
                                                  child: Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      Text(
                                                        _priorityLabel(p),
                                                        style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: _priorityColor(
                                                            p,
                                                          ),
                                                        ),
                                                      ),
                                                      if (priority == p) ...[
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Icon(
                                                          CupertinoIcons
                                                              .checkmark,
                                                          size: 17,
                                                          color: appleRed,
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                );
                                              }).toList(),
                                              cancelButton:
                                                  CupertinoActionSheetAction(
                                                    isDefaultAction: true,
                                                    onPressed: () =>
                                                        Navigator.of(
                                                          sheetCtx,
                                                        ).pop(null),
                                                    child: Text(
                                                      widget.isJapanese
                                                          ? 'キャンセル'
                                                          : 'Cancel',
                                                    ),
                                                  ),
                                            ),
                                      );
                                  if (selected != null) {
                                    setModalState(() => priority = selected);
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        widget.isJapanese ? '優先度' : 'Priority',
                                        style: TextStyle(fontSize: 15),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            _priorityLabel(priority),
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: _priorityColor(priority),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Icon(
                                            CupertinoIcons
                                                .chevron_up_chevron_down,
                                            size: 16,
                                            color: appleSecondaryLabel,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ]),
                            const SizedBox(height: 16),
                            buildGroupedCard([
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      widget.isJapanese
                                          ? '期限を設定'
                                          : 'Set Due',
                                      style: TextStyle(fontSize: 15),
                                    ),
                                    CupertinoSwitch(
                                      value: setDue,
                                      activeTrackColor: appleRed,
                                      onChanged: (val) => setModalState(() {
                                        setDue = val;
                                        if (!val) {
                                          dueTimeOn = false;
                                          notificationOn = false;
                                          duePickerOpen = false;
                                        }
                                      }),
                                    ),
                                  ],
                                ),
                              ),
                              if (setDue) ...[
                                InlineCalendarDatePicker(
                                  selectedDate: dueDate,
                                  onDateChanged: (date) =>
                                      setModalState(() => dueDate = date),
                                  isJapanese: widget.isJapanese,
                                  expanded: true,
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        widget.isJapanese
                                            ? '期限時刻を設定'
                                            : 'Due Time',
                                        style: TextStyle(fontSize: 15),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (dueTimeOn) ...[
                                            buildApplePill(
                                              label:
                                                  '${dueTime.hour.toString().padLeft(2, '0')}:${dueTime.minute.toString().padLeft(2, '0')}',
                                              isActive: false,
                                              onTap: () => setModalState(
                                                () => duePickerOpen = !duePickerOpen,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                          ],
                                          CupertinoSwitch(
                                            value: dueTimeOn,
                                            activeTrackColor: appleRed,
                                            onChanged: (val) =>
                                                setModalState(() {
                                              dueTimeOn = val;
                                              if (val &&
                                                  !hasUserPickedDueTime) {
                                                final target =
                                                    DateTime.now().add(
                                                  const Duration(hours: 1),
                                                );
                                                dueTime = previousDueTime ??
                                                    TimeOfDay(
                                                      hour: target.hour,
                                                      minute: 0,
                                                    );
                                              }
                                            }),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 180),
                                  child: duePickerOpen && dueTimeOn
                                      ? SizedBox(
                                          height: 180,
                                          child: CupertinoDatePicker(
                                            mode: CupertinoDatePickerMode.time,
                                            initialDateTime: DateTime(
                                              dueDate.year,
                                              dueDate.month,
                                              dueDate.day,
                                              dueTime.hour,
                                              dueTime.minute,
                                            ),
                                            use24hFormat: true,
                                            onDateTimeChanged: (value) {
                                              setModalState(() {
                                                hasUserPickedDueTime = true;
                                                dueTime = TimeOfDay(
                                                  hour: value.hour,
                                                  minute: value.minute,
                                                );
                                              });
                                            },
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                              if (setDue)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      widget.isJapanese ? '通知' : 'Notification',
                                      style: TextStyle(fontSize: 15),
                                    ),
                                    CupertinoSwitch(
                                      value: notificationOn,
                                      activeTrackColor: appleRed,
                                      onChanged: (val) => setModalState(
                                        () => notificationOn = val,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (notificationOn)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        widget.isJapanese
                                            ? '通知タイミング'
                                            : 'Notification Time',
                                        style: TextStyle(fontSize: 15),
                                      ),
                                      buildApplePill(
                                        label: _notificationLabel(
                                          notificationMinutesBefore,
                                        ),
                                        isActive: false,
                                        onTap: selectNotificationOffset,
                                      ),
                                    ],
                                  ),
                                ),
                            ]),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appleRed = _palette.accent;
    final appleGroupedBg = _palette.groupedBackground;
    final appleHairline = _palette.hairline;
    final appleSecondaryLabel = _palette.secondaryText;
    final visibleTodos = _filteredTodos;
    final groupByDueDate = _filter == 'Active' && _sortBy == 'Due Date';
    final today = DateUtils.dateOnly(DateTime.now());
    final tomorrow = today.add(Duration(days: 1));

    String dueDateGroup(TodoItem todo) {
      if (!todo.setDue) return 'none';
      final day = DateUtils.dateOnly(todo.dueDate);
      if (day == today) return 'today';
      if (day == tomorrow) return 'tomorrow';
      return '${day.year}-${day.month}-${day.day}';
    }

    String dueDateGroupLabel(TodoItem todo) {
      if (!todo.setDue) {
        return widget.isJapanese ? '期限なし' : 'No Due Date';
      }
      final day = DateUtils.dateOnly(todo.dueDate);
      if (day == today) {
        return widget.isJapanese ? '今日が期限' : 'Due Today';
      }
      if (day == tomorrow) {
        return widget.isJapanese ? '明日が期限' : 'Due Tomorrow';
      }
      return widget.isJapanese
          ? '${day.month}月${day.day}日期限'
          : 'Due ${day.month}/${day.day}';
    }

    String filterLabel(String key) {
      if (!widget.isJapanese) return key;
      switch (key) {
        case 'Active':
          return '未完了';
        case 'Favorite':
          return '重要';
        case 'Completed':
          return '完了';
        default:
          return key;
      }
    }

    return Container(
      color: appleGroupedBg,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: CupertinoSlidingSegmentedControl<String>(
                    groupValue: _filter,
                    children: {
                      for (final key in ['Active', 'Favorite', 'Completed'])
                        key: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            filterLabel(key),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    },
                    onValueChanged: (val) {
                      if (val != null) setState(() => _filter = val);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minSize: 34,
                  color: appleRed,
                  borderRadius: BorderRadius.circular(10),
                  onPressed: () => _showTodoEditor(),
                  child: Icon(
                    CupertinoIcons.plus,
                    color: _palette.onAccent,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 12, bottom: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  widget.isJapanese ? '並べ替え' : 'Sort',
                  style: TextStyle(color: appleSecondaryLabel, fontSize: 13),
                ),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minSize: 32,
                  onPressed: () async {
                    final selected = await showCupertinoModalPopup<String>(
                      context: context,
                      builder: (ctx) => CupertinoActionSheet(
                        title: Text(widget.isJapanese ? '並べ替え' : 'Sort To-Dos'),
                        actions: [
                          for (final option in ['Due Date', 'Title (A-Z)'])
                            CupertinoActionSheetAction(
                              onPressed: () => Navigator.pop(ctx, option),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    option == 'Due Date'
                                        ? (widget.isJapanese
                                              ? '期限日'
                                              : 'Due Date')
                                        : (widget.isJapanese
                                              ? 'タイトル (A–Z)'
                                              : 'Title (A–Z)'),
                                  ),
                                  if (_sortBy == option) ...[
                                    const SizedBox(width: 8),
                                    Icon(
                                      CupertinoIcons.checkmark,
                                      color: appleRed,
                                      size: 17,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                        cancelButton: CupertinoActionSheetAction(
                          isDefaultAction: true,
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
                        ),
                      ),
                    );
                    if (selected != null && mounted) {
                      setState(() => _sortBy = selected);
                    }
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _sortBy == 'Due Date'
                            ? (widget.isJapanese ? '期限日' : 'Due Date')
                            : (widget.isJapanese
                                  ? 'タイトル (A–Z)'
                                  : 'Title (A–Z)'),
                        style: TextStyle(color: appleRed, fontSize: 13),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        CupertinoIcons.chevron_down,
                        color: appleRed,
                        size: 13,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _PullDownRefresh(
              onRefresh: _refreshTodos,
              child: _isLoading
                  ? SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      child: SizedBox(
                        height: MediaQuery.sizeOf(context).height,
                        child: const Center(
                          child: CupertinoActivityIndicator(radius: 14),
                        ),
                      ),
                    )
                  : visibleTodos.isEmpty
                  ? SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      child: SizedBox(
                        height: MediaQuery.sizeOf(context).height * 0.7,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                        Text(
                          widget.isJapanese ? 'タスクがありません' : 'No Reminders',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: appleSecondaryLabel,
                          ),
                        ),
                        const SizedBox(height: 6),
                        CupertinoButton(
                          onPressed: () => _showTodoEditor(),
                          child: Text(
                            widget.isJapanese ? '+ タスクを追加' : '+ New To-Do',
                            style: TextStyle(color: appleRed, fontSize: 14),
                          ),
                        ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    itemCount: 1,
                    itemBuilder: (context, _) {
                      return Container(
                        decoration: BoxDecoration(
                          color: _palette.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            for (
                              int index = 0;
                              index < visibleTodos.length;
                              index++
                            ) ...[
                              if (groupByDueDate &&
                                  (index == 0 ||
                                      dueDateGroup(
                                            visibleTodos[index - 1],
                                          ) !=
                                          dueDateGroup(
                                            visibleTodos[index],
                                          )))
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    16,
                                    index == 0 ? 14 : 12,
                                    16,
                                    6,
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      dueDateGroupLabel(
                                        visibleTodos[index],
                                      ),
                                      style: TextStyle(
                                        color: appleSecondaryLabel,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              Builder(
                                builder: (context) {
                                  final todo = visibleTodos[index];
                                  final dueDateFormat = widget.isJapanese
                                      ? 'yyyy/MM/dd'
                                      : 'MMM d, yyyy';
                                  final dueLabel =
                                      !todo.setDue
                                      ? (widget.isJapanese
                                          ? '期限なし'
                                          : 'No Due Date')
                                      : todo.dueTimeOn && todo.dueTime != null
                                      ? '${DateFormat(dueDateFormat).format(todo.dueDate)} • ${todo.dueTime}'
                                      : DateFormat(
                                          dueDateFormat,
                                        ).format(todo.dueDate);

                                  return InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () =>
                                        _showTodoEditor(existing: todo),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 11,
                                      ),
                                      child: Row(
                                        children: [
                                          GestureDetector(
                                            onTap: () => _toggleComplete(todo),
                                            child: Icon(
                                              todo.isComplete
                                                  ? CupertinoIcons
                                                        .checkmark_circle_fill
                                                  : CupertinoIcons.circle,
                                              size: 24,
                                              color: todo.isComplete
                                                  ? appleRed
                                                  : const Color(0xFFC7C7CC),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  todo.title,
                                                  style: TextStyle(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w600,
                                                    decoration: todo.isComplete
                                                        ? TextDecoration
                                                              .lineThrough
                                                        : TextDecoration.none,
                                                    color: todo.isComplete
                                                        ? appleSecondaryLabel
                                                        : _palette.text,
                                                  ),
                                                ),
                                                if (todo
                                                    .description
                                                    .isNotEmpty) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    todo.description,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      color:
                                                          appleSecondaryLabel,
                                                    ),
                                                  ),
                                                ],
                                                const SizedBox(height: 5),
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      dueLabel,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color:
                                                            appleSecondaryLabel,
                                                      ),
                                                    ),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 6,
                                                            vertical: 1.5,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: _priorityColor(
                                                          todo.priority,
                                                        ).withOpacity(0.14),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              6,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        _priorityLabel(
                                                          todo.priority,
                                                        ),
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: _priorityColor(
                                                            todo.priority,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 6,
                                                            vertical: 1.5,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: _categoryColor(
                                                          todo.category,
                                                        ).withOpacity(0.14),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              6,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        _categoryLabel(
                                                          todo.category,
                                                        ),
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: _categoryColor(
                                                            todo.category,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          CupertinoButton(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                            ),
                                            minSize: 32,
                                            onPressed: () =>
                                                _toggleFavorite(todo),
                                            child: Icon(
                                              todo.isFavorite
                                                  ? CupertinoIcons.star_fill
                                                  : CupertinoIcons.star,
                                              size: 19,
                                              color: todo.isFavorite
                                                  ? Colors.amber
                                                  : appleSecondaryLabel,
                                            ),
                                          ),
                                          CupertinoButton(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                            ),
                                            minSize: 32,
                                            onPressed: () => _deleteTodo(todo),
                                            child: Icon(
                                              CupertinoIcons.trash,
                                              size: 18,
                                              color: appleRed,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                              if (index < visibleTodos.length - 1 &&
                                  (!groupByDueDate ||
                                      dueDateGroup(
                                            visibleTodos[index],
                                          ) ==
                                          dueDateGroup(
                                            visibleTodos[index + 1],
                                          )))
                                Divider(
                                  height: 1,
                                  thickness: 0.5,
                                  indent: 50,
                                  color: appleHairline,
                                ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
          ),
        ],
      ),
    );
  }
}
