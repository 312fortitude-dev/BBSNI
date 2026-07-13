import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

final _notifications = FlutterLocalNotificationsPlugin();
const _channelId = 'daily_goal_reminders';

Future<void> initializeReminders() async {
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Pacific/Auckland'));

  const settings = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    iOS: DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    ),
  );
  await _notifications.initialize(settings: settings);
}

Future<void> requestReminderPermission() async {
  if (Platform.isIOS) {
    await _notifications
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  } else if (Platform.isAndroid) {
    await _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }
}

Future<void> scheduleGoalReminders({
  required bool todayComplete,
  required int hour,
  required String title,
  required String body,
}) async {
  final now = tz.TZDateTime.now(tz.local);
  final today = tz.TZDateTime(tz.local, now.year, now.month, now.day);

  for (var offset = 0; offset < 30; offset++) {
    final day = today.add(Duration(days: offset));
    final id = _notificationId(day);
    final reminder = tz.TZDateTime(
      tz.local,
      day.year,
      day.month,
      day.day,
      hour,
    );

    await _notifications.cancel(id: id);
    if ((offset == 0 && todayComplete) || reminder.isBefore(now)) continue;

    await _notifications.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: reminder,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Daily goal reminders',
          channelDescription: 'Reminders for unfinished daily goals',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: 'daily-goals',
    );
  }
}

Future<void> showChatNotification({
  required String sender,
  required String message,
}) async {
  await _notifications.show(
    id: DateTime.now().millisecondsSinceEpoch.remainder(1000000),
    title: sender,
    body: message,
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'chat_messages',
        'Chat messages',
        channelDescription: 'New BBSNI squad chat messages',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    ),
    payload: 'chat',
  );
}

int _notificationId(tz.TZDateTime day) =>
    (day.year % 100) * 10000 + day.month * 100 + day.day;
