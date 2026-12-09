import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationScheduler {
  static const channel = MethodChannel('dayloop/platform');
  final plugin = FlutterLocalNotificationsPlugin();
  Future<void> Function()? onLinkAvailable;
  Future<void> initialize() async {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'linkAvailable') {
        await onLinkAvailable?.call();
      }
    });
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
      ),
    );
  }

  Future<void> reconcile() => channel.invokeMethod('reconcile');
  Future<void> requestPermission() async {
    await plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    await reconcile();
  }

  Future<void> requestExactAccess() => channel.invokeMethod('exactAccess');
  Future<Map<String, dynamic>> diagnostics() async => Map<String, dynamic>.from(
    await channel.invokeMethod('diagnostics') as Map,
  );
  Future<void> testNotification() => plugin.show(
    id: 990,
    title: 'A small step for a better day',
    body: 'DayLoop notifications are ready. Your task notes stay private.',
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'daily_planning',
        'Daily planning',
        icon: '@drawable/ic_notification',
      ),
    ),
  );
  Future<String?> consumeLink() => channel.invokeMethod<String>('consumeLink');
}
