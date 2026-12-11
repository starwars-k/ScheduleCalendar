import 'dart:convert';
import 'dart:js_interop';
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
    final registration =
        await web.window.navigator.serviceWorker.ready.toDart;
    final applicationServerKey = _decodeBase64Url(vapidPublicKey);
    final options = web.PushSubscriptionOptionsInit(
      userVisibleOnly: true,
      applicationServerKey: applicationServerKey.toJS,
    );
    final subscription =
        await registration.pushManager.subscribe(options).toDart;
    final p256dhBuffer = subscription.getKey('p256dh');
    final authBuffer = subscription.getKey('auth');
    if (p256dhBuffer == null || authBuffer == null) return null;
    final p256dh = base64UrlEncode(
      p256dhBuffer.toDart.asUint8List(),
    ).replaceAll('=', '');
    final auth = base64UrlEncode(
      authBuffer.toDart.asUint8List(),
    ).replaceAll('=', '');
    return {
      'endpoint': subscription.endpoint,
      'p256dh': p256dh,
      'auth': auth,
    };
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
  } catch (_) {}
}
