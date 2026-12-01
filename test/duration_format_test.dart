import 'package:blockit_clone/core/utils/duration_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('minutes under an hour, decimal hours above', () {
    expect(formatDuration(0), '0m');
    expect(formatDuration(45), '45m');
    expect(formatDuration(59), '59m');
    expect(formatDuration(60), '1h');
    expect(formatDuration(90), '1.5h');
    expect(formatDuration(100), '1.7h');
    expect(formatDuration(120), '2h');
    expect(formatDuration(61), '1h'); // rounds to the nearest tenth
    expect(formatDurationLong(1), '1 minute');
    expect(formatDurationLong(30), '30 minutes');
    expect(formatDurationLong(60), '1 hour');
    expect(formatDurationLong(150), '2.5 hours');
  });
}
