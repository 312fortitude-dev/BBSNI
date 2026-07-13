import 'package:bbsni_flutter/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('daily challenge contains seven uniquely identified goals', () {
    expect(dailyTasks, hasLength(7));
    expect(dailyTasks.map((task) => task.id).toSet(), hasLength(7));
    expect(totalTasks, dailyTasks.length);
  });
}
