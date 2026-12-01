import 'package:calendar_frontend/app_icon_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('schedule_calendar/app_icon');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('returns unsupported when a platform has no icon handler', () async {
    expect(await AppIconService.apply(AppIconStyle.slate), isFalse);
  });

  test('sends the selected style to the platform handler', () async {
    MethodCall? receivedCall;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          receivedCall = call;
          return true;
        });

    expect(await AppIconService.apply(AppIconStyle.sand), isTrue);
    expect(receivedCall?.method, 'setAppIcon');
    expect(receivedCall?.arguments, {'icon': 'sand'});
  });
}
