// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:typed_data';
import 'dart:convert';

Future<bool> requestBrowserNotificationPermission() async {
  if (!html.Notification.supported) return false;
  if (html.Notification.permission == 'granted') return true;
  final permission = await html.Notification.requestPermission();
  return permission == 'granted';
}

void showBrowserNotification(String title, String body) {
  if (!html.Notification.supported) return;
  if (html.Notification.permission == 'granted') {
    html.window.navigator.serviceWorker?.ready.then((registration) {
      registration.showNotification(title, {
        'body': body,
        'icon': 'icons/Icon-192.png',
        'badge': 'icons/Icon-192.png',
      });
    }).catchError((_) {
      html.Notification(title, body: body);
    });
  }
}

Uint8List _urlBase64ToUint8Array(String value) {
  final padding = '=' * ((4 - value.length % 4) % 4);
  final normalized = (value + padding).replaceAll('-', '+').replaceAll('_', '/');
  return Uint8List.fromList(base64.decode(normalized));
}

Future<Map<String, String>?> subscribeToWebPush(String vapidPublicKey) async {
  final registration = await html.window.navigator.serviceWorker?.ready;
  if (registration == null) return null;
  final subscription = await registration.pushManager?.subscribe({
    'userVisibleOnly': true,
    'applicationServerKey': _urlBase64ToUint8Array(vapidPublicKey),
  });
  if (subscription == null) return null;
  final keys = subscription.getKey('p256dh');
  final auth = subscription.getKey('auth');
  if (keys == null || auth == null) return null;
  return {
    'endpoint': subscription.endpoint ?? '',
    'p256dh': base64UrlEncode(Uint8List.view(keys)),
    'auth': base64UrlEncode(Uint8List.view(auth)),
  };
}
