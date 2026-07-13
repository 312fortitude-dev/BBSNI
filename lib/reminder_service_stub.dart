Future<void> initializeReminders() async {}

Future<void> requestReminderPermission() async {}

Future<void> scheduleGoalReminders({
  required bool todayComplete,
  required int hour,
  required String title,
  required String body,
}) async {}

Future<void> showChatNotification({
  required String sender,
  required String message,
}) async {}
