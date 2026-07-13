import 'dart:io' show Platform;

import 'package:health/health.dart';

class StepSyncResult {
  const StepSyncResult({required this.steps, required this.source, this.error});

  final int steps;
  final String source;
  final String? error;

  bool get ok => error == null;
}

Future<StepSyncResult> fetchDeviceStepsForDay(DateTime day) async {
  if (!Platform.isIOS && !Platform.isAndroid) {
    return const StepSyncResult(
      steps: 0,
      source: 'Unsupported',
      error: 'Device step sync only works on iOS or Android.',
    );
  }

  final start = DateTime(day.year, day.month, day.day);
  final end = start.add(const Duration(days: 1));
  final health = Health();
  final types = [HealthDataType.STEPS];

  try {
    await health.configure();
    if (Platform.isAndroid && !await health.isHealthConnectAvailable()) {
      return const StepSyncResult(
        steps: 0,
        source: 'Health Connect',
        error:
            'Health Connect is not available. Install or enable Health Connect, then try again.',
      );
    }

    final allowed = await health.requestAuthorization(types);
    if (!allowed) {
      return const StepSyncResult(
        steps: 0,
        source: 'Health',
        error: 'Step permission was not granted.',
      );
    }

    final steps = await health.getTotalStepsInInterval(start, end) ?? 0;

    return StepSyncResult(
      steps: steps,
      source: Platform.isIOS ? 'Apple Health' : 'Health Connect',
    );
  } catch (e) {
    return StepSyncResult(
      steps: 0,
      source: Platform.isIOS ? 'Apple Health' : 'Health Connect',
      error: e.toString(),
    );
  }
}
