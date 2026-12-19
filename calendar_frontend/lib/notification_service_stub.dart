Future<bool> requestBrowserNotificationPermission() async => false;

bool isBrowserNotificationPermissionGranted() => false;

Future<Map<String, String>?> subscribeToWebPush(String vapidPublicKey) async =>
    null;

void showBrowserNotification(String title, String body) {}
