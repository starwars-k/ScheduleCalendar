import 'dart:async';
import 'package:flutter/material.dart';
import 'package:calendar_frontend/event_model.dart';
import 'package:calendar_frontend/payroll_models.dart';
import 'package:calendar_frontend/todo_model.dart';
import 'package:calendar_frontend/initialSetupPage.dart';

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
  );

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

  void resetTrial() {
    remainingSeconds = 1200;
    _initData();
    onUpdate?.call();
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
    final y = now.year;
    final m = now.month;

    jobs = [
      const PayrollJob(
        id: 1,
        title: 'Cafe Barista (Part-time)',
        place: 'Tokyo Cafe',
        salaryType: 'HOURLY',
        salaryAmount: 1200,
      ),
    ];

    bonuses = [
      PayrollBonus(
        id: 1,
        jobId: 1,
        title: 'Summer Bonus',
        amount: 15000,
        bonusDate: DateTime(y, m, 15),
        memo: 'Bonus memo',
      ),
    ];

    final d1 = now.day > 5 ? now.day - 5 : 1;
    final d2 = now.day > 2 ? now.day - 2 : 1;
    final d3 = now.day < 28 ? now.day + 2 : 28;

    events = [
      DailyEvent(
        id: 1,
        title: 'Morning Shift @ Cafe',
        description: 'Morning shift',
        startTime: DateTime(y, m, d1, 9, 0),
        endTime: DateTime(y, m, d1, 15, 0),
        eventType: 'Job',
        repeatType: null,
        isAllDay: false,
        isRepeating: false,
        isPaidJob: true,
        jobId: 1,
        shiftSalary: 1200,
      ),
      DailyEvent(
        id: 2,
        title: 'Afternoon Shift @ Cafe',
        description: 'Afternoon shift',
        startTime: DateTime(y, m, d2, 13, 0),
        endTime: DateTime(y, m, d2, 18, 0),
        eventType: 'Job',
        repeatType: null,
        isAllDay: false,
        isRepeating: false,
        isPaidJob: true,
        jobId: 1,
        shiftSalary: 1200,
      ),
      DailyEvent(
        id: 3,
        title: 'Morning Shift @ Cafe',
        description: 'Morning shift',
        startTime: DateTime(y, m, d3, 9, 0),
        endTime: DateTime(y, m, d3, 15, 0),
        eventType: 'Job',
        repeatType: null,
        isAllDay: false,
        isRepeating: false,
        isPaidJob: true,
        jobId: 1,
        shiftSalary: 1200,
      ),
    ];

    todos = [
      TodoItem(
        id: 1,
        title: 'Prepare weekly shift report',
        category: 'Job',
        priority: 'HIGH',
        dueDate: DateTime(y, m, now.day + 1),
        isComplete: false,
      ),
      TodoItem(
        id: 2,
        title: 'Pick up cafe uniform',
        category: 'Personal',
        priority: 'MEDIUM',
        dueDate: DateTime(y, m, now.day + 3),
        isComplete: false,
      ),
    ];
  }

  int _nextId = 100;

  DailyEvent addEvent(DailyEvent ev) {
    final c = ev.copyWith(id: _nextId++);
    events.add(c);
    onUpdate?.call();
    return c;
  }

  void updateEvent(DailyEvent ev) {
    final i = events.indexWhere((e) => e.id == ev.id);
    if (i != -1) {
      events[i] = ev;
      onUpdate?.call();
    }
  }

  void deleteEvent(int id) {
    events.removeWhere((e) => e.id == id);
    onUpdate?.call();
  }

  PayrollJob addJob(PayrollJob j) {
    final c = j.copyWith(id: _nextId++);
    jobs.add(c);
    onUpdate?.call();
    return c;
  }

  void updateJob(PayrollJob j) {
    final i = jobs.indexWhere((job) => job.id == j.id);
    if (i != -1) {
      jobs[i] = j;
      onUpdate?.call();
    }
  }

  void deleteJob(int id) {
    jobs.removeWhere((j) => j.id == id);
    bonuses.removeWhere((b) => b.jobId == id);
    for (var i = 0; i < events.length; i++) {
      if (events[i].jobId == id) {
        events[i] = events[i].copyWith(jobId: null, isPaidJob: false);
      }
    }
    onUpdate?.call();
  }

  PayrollBonus addBonus(PayrollBonus b) {
    final c = b.copyWith(id: _nextId++);
    bonuses.add(c);
    onUpdate?.call();
    return c;
  }

  void updateBonus(PayrollBonus b) {
    final i = bonuses.indexWhere((x) => x.id == b.id);
    if (i != -1) {
      bonuses[i] = b;
      onUpdate?.call();
    }
  }

  void deleteBonus(int id) {
    bonuses.removeWhere((b) => b.id == id);
    onUpdate?.call();
  }

  TodoItem addTodo(TodoItem t) {
    final c = t.copyWith(id: _nextId++);
    todos.add(c);
    onUpdate?.call();
    return c;
  }

  void updateTodo(TodoItem t) {
    final i = todos.indexWhere((x) => x.id == t.id);
    if (i != -1) {
      todos[i] = t;
      onUpdate?.call();
    }
  }

  void deleteTodo(int id) {
    todos.removeWhere((t) => t.id == id);
    onUpdate?.call();
  }

  void toggleTodo(int id) {
    final i = todos.indexWhere((t) => t.id == id);
    if (i != -1) {
      todos[i] = todos[i].copyWith(isComplete: !todos[i].isComplete);
      onUpdate?.call();
    }
  }

  void updateSettings(UserAppSettings s) {
    appSettings = s;
    onUpdate?.call();
  }
}
