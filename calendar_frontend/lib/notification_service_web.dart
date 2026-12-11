import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<bool> requestBrowserNotificationPermission() async {
  try {
    if (web.Notification.permission == 'granted') return true;
    final permission = await web.Notification.requestPermission().toDart;
    return permission.toDart == 'granted';
  } catch (_) {
    return false;
  }
}

Future<Map<String, String>?> subscribeToWebPush(String vapidPublicKey) async {
  try {
    final navigator = web.window.navigator;
    if (navigator.getProperty<JSAny?>('serviceWorker'.toJS) == null) return null;
    final registration = await navigator.serviceWorker.ready.toDart;
    if (registration.getProperty<JSAny?>('pushManager'.toJS) == null) return null;

    final pushManager = registration.pushManager;
    final applicationServerKey = _decodeBase64Url(vapidPublicKey);
    final options = web.PushSubscriptionOptionsInit(
      userVisibleOnly: true,
      applicationServerKey: applicationServerKey.toJS,
    );
    final subscription = await pushManager.subscribe(options).toDart;
    final keys = <String, String>{};

    for (final name in ['p256dh', 'auth']) {
      final key = subscription.getKey(name);
      if (key == null) return null;
      final bytes = key.toDart.asUint8List();
      keys[name] = base64UrlEncode(bytes).replaceAll('=', '');
    }

    return {'endpoint': subscription.endpoint, ...keys};
  } catch (_) {
    return null;
  }
}

Uint8List _decodeBase64Url(String value) {
  final normalized = value.replaceAll('-', '+').replaceAll('_', '/');
  final padded = normalized.padRight((normalized.length + 3) ~/ 4 * 4, '=');
  return Uint8List.fromList(base64Decode(padded));
}

void showBrowserNotification(String title, String body) {
  try {
    if (web.Notification.permission == 'granted') {
      web.Notification(title, web.NotificationOptions(body: body));
    }
  } catch (_) {
    // Notifications may be unavailable in the current browser.
  }
}
