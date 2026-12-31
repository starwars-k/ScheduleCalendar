import 'dart:async';
import 'package:flutter/material.dart';
import 'package:calendar_frontend/event_model.dart';
import 'package:calendar_frontend/payroll_models.dart';
import 'package:calendar_frontend/todo_model.dart';
import 'package:calendar_frontend/user_app_settings.dart';

const Object _unset = Object();

class TrialModeService {
  static final TrialModeService _instance = TrialModeService._internal();
  factory TrialModeService() => _instance;
  TrialModeService._internal();

  bool isTrialMode = false;
  int remainingSeconds = 1200;
  Timer? _timer;
  VoidCallback? onExpired;
  VoidCallback? onUpdate;

  List<DailyEvent> events = [];
  List<PayrollJob> jobs = [];
  List<PayrollBonus> bonuses = [];
  List<TodoItem> todos = [];
  UserAppSettings appSettings = const UserAppSettings(
    currency: 'JPY',
    taxEnabled: true,
    taxRatePercent: 10.0,
    monthlyPayrollTarget: 150000,
    yearlyPayrollTarget: 1800000,
    setupComplete: true,
    timezone: 'Asia/Tokyo',
  );

  bool _isJaLang(String? lang) {
    final resolvedLang = lang ?? appSettings.language;
    return resolvedLang != null &&
        resolvedLang.toLowerCase().startsWith('ja');
  }

  void startTrial({VoidCallback? onExpiredCb, VoidCallback? onUpdateCb}) {
    isTrialMode = true;
    onExpired = onExpiredCb;
    onUpdate = onUpdateCb;
    remainingSeconds = 1200;
    _initData();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (remainingSeconds > 0) {
        remainingSeconds--;
        onUpdate?.call();
      } else {
        t.cancel();
        isTrialMode = false;
        onExpired?.call();
      }
    });
  }

  void exitTrial() {
    _timer?.cancel();
    _timer = null;
    isTrialMode = false;
    events.clear();
    jobs.clear();
    bonuses.clear();
    todos.clear();
    onUpdate?.call();
  }

  String get formattedRemainingTime {
    final m = remainingSeconds ~/ 60;
    final s = remainingSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _initData() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final y = today.year;
    final m = today.month;
    final isJa = _isJaLang(null);

    jobs = [
      PayrollJob(
        id: 1,
        title: isJa ? 'カフェバリスタ（アルバイト）' : 'Cafe Barista (Part-time)',
        place: isJa ? '東京カフェ' : 'Tokyo Cafe',
        salaryType: 'HOURLY',
        salaryAmount: 1200,
      ),
    ];

    bonuses = [
      PayrollBonus(
        id: 1,
        jobId: 1,
        title: isJa ? '夏季ボーナス' : 'Summer Bonus',
        amount: 15000,
        bonusDate: DateTime(y, m, 15),
        memo: isJa ? 'ボーナス補足' : 'Bonus memo',
      ),
    ];

    final d1 = today.day > 5 ? today.day - 5 : 1;
    final d2 = today.day > 2 ? today.day - 2 : 1;
    final d3 = today.day < 28 ? today.day + 2 : 28;

    events = [
      DailyEvent(
        id: 1,
        title: isJa ? 'カフェ早番シフト' : 'Morning Shift @ Cafe',
        description: isJa ? '早番シフト' : 'Morning shift',
        startTime: DateTime(y, m, d1, 9, 0),
        endTime: DateTime(y, m, d1, 15, 0),
        eventType: 'Job',
        repeatType: null,
        isAllDay: false,
        isRepeating: false,
        isPaidJob: true,
        jobId: 1,
        shiftSalary: 1200,
        timezone: appSettings.timezone,
        startTimezone: appSettings.timezone,
        endTimezone: appSettings.timezone,
      ),
      DailyEvent(
        id: 2,
        title: isJa ? 'カフェ遅番シフト' : 'Afternoon Shift @ Cafe',
        description: isJa ? '遅番シフト' : 'Afternoon shift',
        startTime: DateTime(y, m, d2, 13, 0),
        endTime: DateTime(y, m, d2, 18, 0),
        eventType: 'Job',
        repeatType: null,
        isAllDay: false,
        isRepeating: false,
        isPaidJob: true,
        jobId: 1,
        shiftSalary: 1200,
        timezone: appSettings.timezone,
        startTimezone: appSettings.timezone,
        endTimezone: appSettings.timezone,
      ),
      DailyEvent(
        id: 3,
        title: isJa ? 'カフェ早番シフト' : 'Morning Shift @ Cafe',
        description: isJa ? '早番シフト' : 'Morning shift',
        startTime: DateTime(y, m, d3, 9, 0),
        endTime: DateTime(y, m, d3, 15, 0),
        eventType: 'Job',
        repeatType: null,
        isAllDay: false,
        isRepeating: false,
        isPaidJob: true,
        jobId: 1,
        shiftSalary: 1200,
        timezone: appSettings.timezone,
        startTimezone: appSettings.timezone,
        endTimezone: appSettings.timezone,
      ),
      DailyEvent(
        id: 4,
        title: isJa ? 'お試し版へようこそ' : 'Welcome to Trial Mode',
        description: isJa
            ? 'お試し版では画面を閉じるとデータがリセットされます。'
            : 'Data resets when you close the trial screen.',
        startTime: DateTime(today.year, today.month, today.day, 0, 0),
        endTime: DateTime(today.year, today.month, today.day, 23, 59),
        eventType: 'Personal',
        repeatType: null,
        isAllDay: true,
        isRepeating: false,
        timezone: appSettings.timezone,
        startTimezone: appSettings.timezone,
        endTimezone: appSettings.timezone,
      ),
    ];

    todos = [
      TodoItem(
        id: 1,
        title: isJa ? '週次シフトレポートを作成' : 'Prepare weekly shift report',
        category: 'Job',
        priority: 'HIGH',
        dueDate: DateTime(today.year, today.month, today.day + 1),
        isComplete: false,
        dueTimeOn: false,
      ),
      TodoItem(
        id: 2,
        title: isJa ? 'カフェの制服を受け取る' : 'Pick up cafe uniform',
        category: 'Personal',
        priority: 'MEDIUM',
        dueDate: DateTime(today.year, today.month, today.day + 3),
        isComplete: false,
        dueTimeOn: false,
      ),
    ];
    for (final todo in List<TodoItem>.from(todos)) {
      _syncTodoEvent(todo);
    }
  }

  int _nextId = 100;

  DailyEvent _cloneEvent(
    DailyEvent ev, {
    int? id,
    Object? jobId = _unset,
    bool? isPaidJob,
  }) {
    final json = Map<String, dynamic>.from(ev.toJson());
    if (id != null) json['id'] = id;
    if (!identical(jobId, _unset)) json['jobId'] = jobId;
    if (isPaidJob != null) json['isPaidJob'] = isPaidJob;
    return DailyEvent.fromJson(json);
  }

  DailyEvent addEvent(DailyEvent ev) {
    final c = _cloneEvent(ev, id: _nextId++);
    events.add(c);
    _notifyDataChanged();
    return c;
  }

  void updateEvent(DailyEvent ev) {
    final i = events.indexWhere((e) => e.id == ev.id);
    if (i != -1) {
      events[i] = ev;
      _notifyDataChanged();
    }
  }

  void deleteEvent(int id) {
    events.removeWhere((e) => e.id == id);
    _notifyDataChanged();
  }

  PayrollJob addJob(PayrollJob j) {
    final c = PayrollJob(
      id: _nextId++,
      title: j.title,
      place: j.place,
      salaryType: j.salaryType,
      salaryAmount: j.salaryAmount,
    );
    jobs.add(c);
    _notifyDataChanged();
    return c;
  }

  void updateJob(PayrollJob j) {
    final i = jobs.indexWhere((job) => job.id == j.id);
    if (i != -1) {
      jobs[i] = j;
      _notifyDataChanged();
    }
  }

  void deleteJob(int id) {
    jobs.removeWhere((j) => j.id == id);
    bonuses.removeWhere((b) => b.jobId == id);
    for (var i = 0; i < events.length; i++) {
      if (events[i].jobId == id) {
        events[i] = _cloneEvent(events[i], jobId: null, isPaidJob: false);
      }
    }
    _notifyDataChanged();
  }

  PayrollBonus addBonus(PayrollBonus b) {
    final c = PayrollBonus(
      id: _nextId++,
      jobId: b.jobId,
      title: b.title,
      amount: b.amount,
      bonusDate: b.bonusDate,
      memo: b.memo,
    );
    bonuses.add(c);
    _notifyDataChanged();
    return c;
  }

  void updateBonus(PayrollBonus b) {
    final i = bonuses.indexWhere((x) => x.id == b.id);
    if (i != -1) {
      bonuses[i] = b;
      _notifyDataChanged();
    }
  }

  void deleteBonus(int id) {
    bonuses.removeWhere((b) => b.id == id);
    _notifyDataChanged();
  }

  TodoItem addTodo(TodoItem t) {
    final c = TodoItem(
      id: _nextId++,
      title: t.title,
      description: t.description,
      category: t.category,
      priority: t.priority,
      isFavorite: t.isFavorite,
      dueDate: t.dueDate,
      setDue: t.setDue,
      isComplete: t.isComplete,
      dueTimeOn: t.dueTimeOn,
      dueTime: t.dueTime,
      reminder: t.reminder,
      timezone: t.timezone,
      linkedEventId: t.linkedEventId,
    );
    todos.add(c);
    final syncedTodo = _syncTodoEvent(c);
    _notifyDataChanged();
    return syncedTodo;
  }

  void updateTodo(TodoItem t) {
    final i = todos.indexWhere((x) => x.id == t.id);
    if (i != -1) {
      todos[i] = t;
      _syncTodoEvent(t);
      _notifyDataChanged();
    }
  }

  void deleteTodo(int id) {
    final todoIndex = todos.indexWhere((todo) => todo.id == id);
    if (todoIndex == -1) return;
    final todo = todos[todoIndex];
    todos.removeWhere((t) => t.id == id);
    events.removeWhere(
      (event) =>
          event.linkedTodoId == id || event.id == todo.linkedEventId,
    );
    _notifyDataChanged();
  }

  void updateSettings(UserAppSettings s) {
    final languageChanged = s.language != appSettings.language;
    appSettings = s;
    if (isTrialMode && languageChanged) {
      applyLanguage(s.language);
    } else {
      _notifyDataChanged();
    }
  }

  void applyLanguage(String language) {
    final isJa = _isJaLang(language);
    final normalizedLang = isJa ? 'ja' : 'en';
    appSettings = appSettings.copyWith(language: normalizedLang);

    for (var i = 0; i < jobs.length; i++) {
      final job = jobs[i];
      if (job.id != 1) continue;
      final titleIsSample =
          job.title == 'Cafe Barista (Part-time)' ||
          job.title == 'カフェバリスタ（アルバイト）';
      final placeIsSample = job.place == 'Tokyo Cafe' || job.place == '東京カフェ';
      jobs[i] = PayrollJob(
        id: job.id,
        title: titleIsSample
            ? (isJa ? 'カフェバリスタ（アルバイト）' : 'Cafe Barista (Part-time)')
            : job.title,
        place: placeIsSample ? (isJa ? '東京カフェ' : 'Tokyo Cafe') : job.place,
        salaryType: job.salaryType,
        salaryAmount: job.salaryAmount,
      );
    }

    for (var i = 0; i < bonuses.length; i++) {
      final bonus = bonuses[i];
      if (bonus.id != 1) continue;
      final titleIsSample =
          bonus.title == 'Summer Bonus' || bonus.title == '夏季ボーナス';
      final memoIsSample =
          bonus.memo == 'Bonus memo' || bonus.memo == 'ボーナス補足';
      bonuses[i] = PayrollBonus(
        id: bonus.id,
        jobId: bonus.jobId,
        title: titleIsSample
            ? (isJa ? '夏季ボーナス' : 'Summer Bonus')
            : bonus.title,
        amount: bonus.amount,
        bonusDate: bonus.bonusDate,
        memo: memoIsSample ? (isJa ? 'ボーナス補足' : 'Bonus memo') : bonus.memo,
      );
    }

    for (var i = 0; i < todos.length; i++) {
      final todo = todos[i];
      final enTitle = todo.id == 1
          ? 'Prepare weekly shift report'
          : todo.id == 2
              ? 'Pick up cafe uniform'
              : null;
      final jaTitle = todo.id == 1
          ? '週次シフトレポートを作成'
          : todo.id == 2
              ? 'カフェの制服を受け取る'
              : null;
      if (enTitle == null || jaTitle == null) continue;
      if (todo.title != enTitle && todo.title != jaTitle) continue;
      todos[i] = TodoItem(
        id: todo.id,
        title: isJa ? jaTitle : enTitle,
        description: todo.description,
        category: todo.category,
        priority: todo.priority,
        isFavorite: todo.isFavorite,
        dueDate: todo.dueDate,
        setDue: todo.setDue,
        isComplete: todo.isComplete,
        dueTimeOn: todo.dueTimeOn,
        dueTime: todo.dueTime,
        reminder: todo.reminder,
        timezone: todo.timezone,
        linkedEventId: todo.linkedEventId,
      );
    }

    for (var i = 0; i < events.length; i++) {
      final event = events[i];
      String? enTitle;
      String? jaTitle;
      String? enDescription;
      String? jaDescription;
      if (event.id == 1 || event.id == 3) {
        enTitle = 'Morning Shift @ Cafe';
        jaTitle = 'カフェ早番シフト';
        enDescription = 'Morning shift';
        jaDescription = '早番シフト';
      } else if (event.id == 2) {
        enTitle = 'Afternoon Shift @ Cafe';
        jaTitle = 'カフェ遅番シフト';
        enDescription = 'Afternoon shift';
        jaDescription = '遅番シフト';
      } else if (event.id == 4) {
        enTitle = 'Welcome to Trial Mode';
        jaTitle = 'お試し版へようこそ';
        enDescription = 'Data resets when you close the trial screen.';
        jaDescription = 'お試し版では画面を閉じるとデータがリセットされます。';
      } else if (event.linkedTodoId == 1) {
        enTitle = 'Prepare weekly shift report';
        jaTitle = '週次シフトレポートを作成';
      } else if (event.linkedTodoId == 2) {
        enTitle = 'Pick up cafe uniform';
        jaTitle = 'カフェの制服を受け取る';
      }
      if (enTitle == null || jaTitle == null) continue;

      final json = Map<String, dynamic>.from(event.toJson());
      if (event.title == enTitle || event.title == jaTitle) {
        json['title'] = isJa ? jaTitle : enTitle;
      }
      if (enDescription != null &&
          jaDescription != null &&
          (event.description == enDescription ||
              event.description == jaDescription)) {
        json['description'] = isJa ? jaDescription : enDescription;
      }
      events[i] = DailyEvent.fromJson(json);
    }

    _notifyDataChanged();
  }

  TodoItem _syncTodoEvent(TodoItem todo) {
    DailyEvent? existingEvent;
    for (final event in events) {
      if (event.linkedTodoId == todo.id) {
        existingEvent = event;
        break;
      }
    }
    events.removeWhere(
      (event) =>
          event.linkedTodoId == todo.id ||
          (todo.linkedEventId != null && event.id == todo.linkedEventId),
    );
    final linkedEventId =
        existingEvent?.id ?? todo.linkedEventId ?? _nextId++;
    final syncedTodo = TodoItem(
      id: todo.id,
      title: todo.title,
      description: todo.description,
      category: todo.category,
      priority: todo.priority,
      isFavorite: todo.isFavorite,
      dueDate: todo.dueDate,
      setDue: todo.setDue,
      isComplete: todo.isComplete,
      dueTimeOn: todo.dueTimeOn,
      dueTime: todo.dueTime,
      reminder: todo.reminder,
      timezone: todo.timezone,
      linkedEventId: linkedEventId,
    );
    final todoIndex = todos.indexWhere((item) => item.id == todo.id);
    if (todoIndex != -1) todos[todoIndex] = syncedTodo;

    final dueDate = todo.dueDate;
    var endTime = DateTime(dueDate.year, dueDate.month, dueDate.day, 23, 59);
    if (todo.dueTimeOn && todo.dueTime != null) {
      final timeParts = todo.dueTime!.split(':');
      final hour = timeParts.isNotEmpty ? int.tryParse(timeParts[0]) : null;
      final minute = timeParts.length > 1 ? int.tryParse(timeParts[1]) : null;
      if (hour != null && minute != null) {
        endTime = DateTime(
          dueDate.year,
          dueDate.month,
          dueDate.day,
          hour,
          minute,
        );
      }
    }
    events.add(
      DailyEvent(
        id: linkedEventId,
        title: todo.title,
        description: todo.description,
        startTime: DateTime(dueDate.year, dueDate.month, dueDate.day),
        endTime: endTime,
        eventType: todo.category,
        repeatType: null,
        isAllDay: !todo.dueTimeOn,
        isRepeating: false,
        isTodo: true,
        isComplete: todo.isComplete,
        linkedTodoId: todo.id,
        timezone: appSettings.timezone,
        startTimezone: appSettings.timezone,
        endTimezone: appSettings.timezone,
      ),
    );
    return syncedTodo;
  }

  void _notifyDataChanged() {
    onUpdate?.call();
  }
}
