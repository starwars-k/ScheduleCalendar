// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:convert';
import 'dart:js_util' as js_util;
import 'dart:typed_data';

Future<bool> requestBrowserNotificationPermission() async {
  if (!html.Notification.supported) return false;
  if (html.Notification.permission == 'granted') return true;
  final permission = await html.Notification.requestPermission();
  return permission == 'granted';
}

Future<Map<String, String>?> subscribeToWebPush(String vapidPublicKey) async {
  final serviceWorker = js_util.getProperty<Object?>(
    html.window.navigator,
    'serviceWorker',
  );
  if (serviceWorker == null) return null;

  final ready = js_util.getProperty<Object>(serviceWorker, 'ready');
  final registration = await js_util.promiseToFuture<Object>(ready);
  final pushManager = js_util.getProperty<Object?>(registration, 'pushManager');
  if (pushManager == null) return null;

  final applicationServerKey = _decodeBase64Url(vapidPublicKey);
  final uint8Array = js_util.callConstructor(
    js_util.getProperty<Object>(html.window, 'Uint8Array'),
    [applicationServerKey],
  );
  final options = js_util.jsify({
    'userVisibleOnly': true,
    'applicationServerKey': uint8Array,
  });
  final subscriptionPromise = js_util.callMethod<Object>(
    pushManager,
    'subscribe',
    [options],
  );
  final subscription = await js_util.promiseToFuture<Object>(
    subscriptionPromise,
  );
  final endpoint = js_util.getProperty<String>(subscription, 'endpoint');
  final keys = <String, String>{};
  for (final name in ['p256dh', 'auth']) {
    final key = js_util.callMethod<Object?>(subscription, 'getKey', [name]);
    if (key == null) return null;
    final value = js_util.dartify(key);
    final bytes = value is ByteBuffer
        ? value.asUint8List()
        : value is Uint8List
        ? value
        : value is List
        ? Uint8List.fromList(value.cast<int>())
        : null;
    if (bytes == null) return null;
    keys[name] = base64UrlEncode(bytes).replaceAll('=', '');
  }
  return {'endpoint': endpoint, ...keys};
}

Uint8List _decodeBase64Url(String value) {
  final normalized = value.replaceAll('-', '+').replaceAll('_', '/');
  final padded = normalized.padRight((normalized.length + 3) ~/ 4 * 4, '=');
  return Uint8List.fromList(base64Decode(padded));
}

void showBrowserNotification(String title, String body) {
  if (!html.Notification.supported) return;
  if (html.Notification.permission == 'granted') {
    html.Notification(title, body: body);
  }
}
