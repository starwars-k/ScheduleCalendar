import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'trial_mode_service.dart';
import 'event_model.dart';

const List<String> kEventTypePresetColors = [
  '#448AFF', '#69F0AE', '#FFAB40', '#FF4081', '#E040FB',
  '#2962FF', '#00C853', '#FF6D00', '#D50000', '#AA00FF',
  '#00ACC1', '#00897B', '#7CB342', '#F4511E', '#8E24AA',
  '#3949AB', '#5E35B1', '#039BE5', '#43A047', '#C0CA33',
  '#FDD835', '#FB8C00', '#6D4C41', '#546E7A', '#EC407A',
  '#26A69A', '#AB47BC', '#29B6F6', '#9CCC65', '#C51162',
];

class UserEventTypeItem {
  final int id;
  final String typeKey;
  final String name;
  final String colorHex;
  final bool isRenamed;
  final int sortOrder;
  final bool canRename;
  final bool canDelete;
  final int usageCount;

  const UserEventTypeItem({
    required this.id,
    required this.typeKey,
    required this.name,
    required this.colorHex,
    required this.isRenamed,
    required this.sortOrder,
    required this.canRename,
    required this.canDelete,
    required this.usageCount,
  });

  factory UserEventTypeItem.fromJson(Map<String, dynamic> json) => UserEventTypeItem(
        id: (json['id'] as num).toInt(),
        typeKey: json['typeKey'] as String,
        name: json['name'] as String,
        colorHex: json['colorHex'] as String,
        isRenamed: json['isRenamed'] == true,
        sortOrder: (json['sortOrder'] as num? ?? 0).toInt(),
        canRename: json['canRename'] != false,
        canDelete: json['canDelete'] != false,
        usageCount: (json['usageCount'] as num? ?? 0).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'typeKey': typeKey,
        'name': name,
        'colorHex': colorHex,
        'isRenamed': isRenamed,
        'sortOrder': sortOrder,
        'canRename': canRename,
        'canDelete': canDelete,
        'usageCount': usageCount,
      };

  UserEventTypeItem copyWith({String? name, String? colorHex, bool? isRenamed, int? usageCount}) =>
      UserEventTypeItem(
        id: id,
        typeKey: typeKey,
        name: name ?? this.name,
        colorHex: colorHex ?? this.colorHex,
        isRenamed: isRenamed ?? this.isRenamed,
        sortOrder: sortOrder,
        canRename: canRename,
        canDelete: canDelete,
        usageCount: usageCount ?? this.usageCount,
      );
}

class EventTypeService extends ChangeNotifier {
  static final EventTypeService instance = EventTypeService();

  int eventsRevision = 0;
  List<UserEventTypeItem> _items = const [
    UserEventTypeItem(id: -1, typeKey: 'Task', name: 'Task', colorHex: '#448AFF', isRenamed: false, sortOrder: 0, canRename: false, canDelete: false, usageCount: 0),
    UserEventTypeItem(id: -2, typeKey: 'Job', name: 'Job', colorHex: '#69F0AE', isRenamed: false, sortOrder: 1, canRename: false, canDelete: false, usageCount: 0),
    UserEventTypeItem(id: -3, typeKey: 'Class', name: 'Class', colorHex: '#FFAB40', isRenamed: false, sortOrder: 2, canRename: true, canDelete: true, usageCount: 0),
    UserEventTypeItem(id: -4, typeKey: 'Birthday', name: 'Birthday', colorHex: '#FF4081', isRenamed: false, sortOrder: 3, canRename: false, canDelete: false, usageCount: 0),
    UserEventTypeItem(id: -5, typeKey: 'Personal', name: 'Personal', colorHex: '#E040FB', isRenamed: false, sortOrder: 4, canRename: true, canDelete: true, usageCount: 0),
  ];

  List<UserEventTypeItem> get items => List.unmodifiable(_items);
  bool get isAtDefaultState {
    if (_items.length != _defaultItems.length) return false;
    for (final defaultItem in _defaultItems) {
      final match = _items.where((item) =>
          item.typeKey == defaultItem.typeKey &&
          item.name == defaultItem.name &&
          item.colorHex.toUpperCase() == defaultItem.colorHex.toUpperCase() &&
          item.isRenamed == false).toList();
      if (match.isEmpty) return false;
    }
    return true;
  }
  List<String> get eventTypeNames => _items.map((item) => item.typeKey).toList();
  List<String> get searchEventTypeNames => [...eventTypeNames, 'Holiday'];

  Color colorFor(String type, Color fallback) {
    if (type == 'Holiday' || type == 'Seasonal') return Colors.grey;
    for (final item in _items) {
      if (item.name.toLowerCase() == type.toLowerCase() || item.typeKey.toLowerCase() == type.toLowerCase()) {
        return Color(int.parse(item.colorHex.substring(1), radix: 16) + 0xFF000000);
      }
    }
    return fallback;
  }

  String labelFor(String type, bool isJapanese) {
    if (type == 'Holiday' || type == 'Seasonal') return isJapanese ? '祝日・行事' : 'Holidays & Seasonal';
    for (final item in _items) {
      if (item.name.toLowerCase() == type.toLowerCase() || item.typeKey.toLowerCase() == type.toLowerCase()) {
        if (item.isRenamed) return item.name;
        switch (item.typeKey) {
          case 'Task':
            return isJapanese ? 'タスク' : 'Todo';
          case 'Job':
            return isJapanese ? '仕事' : 'Job';
          case 'Class':
            return isJapanese ? '授業' : 'Class';
          case 'Birthday':
            return isJapanese ? '誕生日' : 'Birthday';
          case 'Personal':
            return isJapanese ? '個人' : 'Personal';
        }
        return item.name;
      }
    }
    if (type == 'Task') return isJapanese ? 'タスク' : 'Todo';
    return type;
  }

  Future<void> loadFromCache(String username) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('cached_event_types_${username.toLowerCase()}');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      _items = decoded.map((json) => UserEventTypeItem.fromJson(json as Map<String, dynamic>)).toList();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _cache(String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'cached_event_types_${username.toLowerCase()}',
      jsonEncode(_items.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> syncFromBackend({required String backendBaseUrl, required String authToken, required String username, http.Client? client}) async {
    if (TrialModeService().isTrialMode) return;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient.get(
        Uri.parse('$backendBaseUrl/api/event-types'),
        headers: {'Authorization': 'Bearer $authToken', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        eventsRevision++;
        final decoded = jsonDecode(response.body) as List<dynamic>;
        _items = decoded.map((json) => UserEventTypeItem.fromJson(json as Map<String, dynamic>)).toList();
        await _cache(username);
        notifyListeners();
      }
    } finally {
      if (client == null) httpClient.close();
    }
  }

  void clearForLogout() {
    _items = List<UserEventTypeItem>.from(_defaultItems);
    notifyListeners();
  }

  static const List<UserEventTypeItem> _defaultItems = [
    UserEventTypeItem(id: -1, typeKey: 'Task', name: 'Task', colorHex: '#448AFF', isRenamed: false, sortOrder: 0, canRename: false, canDelete: false, usageCount: 0),
    UserEventTypeItem(id: -2, typeKey: 'Job', name: 'Job', colorHex: '#69F0AE', isRenamed: false, sortOrder: 1, canRename: false, canDelete: false, usageCount: 0),
    UserEventTypeItem(id: -3, typeKey: 'Class', name: 'Class', colorHex: '#FFAB40', isRenamed: false, sortOrder: 2, canRename: true, canDelete: true, usageCount: 0),
    UserEventTypeItem(id: -4, typeKey: 'Birthday', name: 'Birthday', colorHex: '#FF4081', isRenamed: false, sortOrder: 3, canRename: false, canDelete: false, usageCount: 0),
    UserEventTypeItem(id: -5, typeKey: 'Personal', name: 'Personal', colorHex: '#E040FB', isRenamed: false, sortOrder: 4, canRename: true, canDelete: true, usageCount: 0),
  ];

  Future<String?> addType({required String backendBaseUrl, required String authToken, required String username, required String name, required String colorHex, http.Client? client}) async {
    final old = List<UserEventTypeItem>.from(_items);
    final temp = UserEventTypeItem(id: -DateTime.now().millisecondsSinceEpoch, typeKey: 'custom_pending', name: name, colorHex: colorHex, isRenamed: true, sortOrder: _items.length, canRename: true, canDelete: true, usageCount: 0);
    _items = [..._items, temp];
    notifyListeners();
    await _cache(username);
    if (TrialModeService().isTrialMode) return null;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient.post(Uri.parse('$backendBaseUrl/api/event-types'),
          headers: {'Authorization': 'Bearer $authToken', 'Content-Type': 'application/json'},
          body: jsonEncode({'name': name, 'colorHex': colorHex}));
      if (response.statusCode == 201) {
        final created = UserEventTypeItem.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
        _items = [..._items.where((item) => item.id != temp.id), created]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        await _cache(username);
        notifyListeners();
        return null;
      }
      final error = _serverError(response);
      _items = old;
      await _cache(username);
      notifyListeners();
      return error;
    } catch (_) {
      _items = old;
      await _cache(username);
      notifyListeners();
      return 'Network error';
    } finally {
      if (client == null) httpClient.close();
    }
  }

  Future<String?> updateType({required String backendBaseUrl, required String authToken, required String username, required UserEventTypeItem item, String? name, String? colorHex, http.Client? client}) async {
    final old = List<UserEventTypeItem>.from(_items);
    final oldName = item.name;
    final newName = name?.trim() ?? item.name;
    _items = _items.map((entry) => entry.id == item.id ? entry.copyWith(name: newName, colorHex: colorHex, isRenamed: name != null && newName != oldName ? true : entry.isRenamed) : entry).toList();
    if (newName != oldName) {
      eventsRevision++;
      await _migrateVisibleType(username, oldName, newName);
    }
    notifyListeners();
    await _cache(username);
    if (TrialModeService().isTrialMode) return null;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient.put(Uri.parse('$backendBaseUrl/api/event-types/${item.id}'),
          headers: {'Authorization': 'Bearer $authToken', 'Content-Type': 'application/json'},
          body: jsonEncode({if (name != null) 'name': newName, if (colorHex != null) 'colorHex': colorHex}));
      if (response.statusCode == 200) {
        final updated = UserEventTypeItem.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
        _items = _items.map((entry) => entry.id == item.id ? updated : entry).toList();
        await _cache(username);
        notifyListeners();
        return null;
      }
      final error = _serverError(response);
      _items = old;
      await _cache(username);
      notifyListeners();
      return error;
    } catch (_) {
      _items = old;
      await _cache(username);
      notifyListeners();
      return 'Network error';
    } finally {
      if (client == null) httpClient.close();
    }
  }

  Future<String?> deleteType({required String backendBaseUrl, required String authToken, required String username, required UserEventTypeItem item, http.Client? client}) async {
    if (TrialModeService().isTrialMode) {
      final used = TrialModeService().events.any((event) => event.eventType.toLowerCase() == item.name.toLowerCase());
      if (used) return 'Cannot delete this event type because it is used by existing events.';
      _items = _items.where((entry) => entry.id != item.id).toList();
      eventsRevision++;
      notifyListeners();
      await _cache(username);
      return null;
    }
    final old = List<UserEventTypeItem>.from(_items);
    _items = _items.where((entry) => entry.id != item.id).toList();
    notifyListeners();
    await _cache(username);
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient.delete(Uri.parse('$backendBaseUrl/api/event-types/${item.id}'),
          headers: {'Authorization': 'Bearer $authToken'});
      if (response.statusCode == 204) {
        eventsRevision++;
        return null;
      }
      final error = _serverError(response);
      _items = old;
      await _cache(username);
      notifyListeners();
      return error;
    } catch (_) {
      _items = old;
      await _cache(username);
      notifyListeners();
      return 'Network error';
    } finally {
      if (client == null) httpClient.close();
    }
  }

  Future<String?> resetToDefaults({required String backendBaseUrl, required String authToken, required String username, http.Client? client}) async {
    final old = List<UserEventTypeItem>.from(_items);
    _items = List<UserEventTypeItem>.from(_defaultItems);
    if (TrialModeService().isTrialMode) {
      eventsRevision++;
      final trial = TrialModeService();
      trial.events = trial.events.map((event) {
        final known = {'Task', 'Job', 'Birthday', 'Class', 'Personal', 'Holiday', 'Seasonal'};
        if (known.contains(event.eventType)) return event;
        final json = event.toJson();
        json['eventType'] = 'Personal';
        return DailyEvent.fromJson(json);
      }).toList();
    }
    notifyListeners();
    await _cache(username);
    if (TrialModeService().isTrialMode) return null;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient.post(Uri.parse('$backendBaseUrl/api/event-types/reset'),
          headers: {'Authorization': 'Bearer $authToken'});
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as List<dynamic>;
        _items = decoded.map((json) => UserEventTypeItem.fromJson(json as Map<String, dynamic>)).toList();
        await _cache(username);
        notifyListeners();
        return null;
      }
      final error = _serverError(response);
      _items = old;
      await _cache(username);
      notifyListeners();
      return error;
    } catch (_) {
      _items = old;
      await _cache(username);
      notifyListeners();
      return 'Network error';
    } finally {
      if (client == null) httpClient.close();
    }
  }

  Future<void> _migrateVisibleType(String username, String oldName, String newName) async {
    final prefs = await SharedPreferences.getInstance();
    final visible = prefs.getBool('calendar_event_type_visible_$oldName');
    if (visible != null) {
      await prefs.setBool('calendar_event_type_visible_$newName', visible);
      await prefs.remove('calendar_event_type_visible_$oldName');
    }
  }

  String _serverError(http.Response response) {
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['error'] is String) return body['error'] as String;
    } catch (_) {}
    return 'Request failed';
  }
}
