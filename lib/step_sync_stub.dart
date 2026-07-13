class StepSyncResult {
  const StepSyncResult({required this.steps, required this.source, this.error});

  final int steps;
  final String source;
  final String? error;

  bool get ok => error == null;
}

Future<StepSyncResult> fetchDeviceStepsForDay(DateTime day) async {
  return const StepSyncResult(
    steps: 0,
    source: 'Unsupported',
    error: 'Device step sync only works in the installed iOS or Android app.',
  );
}
