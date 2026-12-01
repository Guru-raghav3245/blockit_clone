import 'package:blockit_clone/models/habit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final h = Habit(
    id: 'a', name: 'Yoga', startHour: 9, startMinute: 0,
    durationMinutes: 30, startDate: DateTime(2026, 1, 1), targetDays: 30,
  );
  final day = DateTime(2026, 1, 5);

  test('today is missed only once the window has closed', () {
    expect(h.isMissedOn(day, DateTime(2026, 1, 5, 8, 0)), isFalse); // before
    expect(h.isMissedOn(day, DateTime(2026, 1, 5, 9, 15)), isFalse); // during
    expect(h.isMissedOn(day, DateTime(2026, 1, 5, 9, 30)), isTrue); // closed
  });

  test('a completed day is never missed', () {
    final done = h.copyWith(completedDays: {'2026-01-05'});
    expect(done.isMissedOn(day, DateTime(2026, 1, 5, 23, 0)), isFalse);
  });

  final late = Habit(
    id: 'b', name: 'Read', startHour: 23, startMinute: 50,
    durationMinutes: 30, startDate: DateTime(2026, 1, 1), targetDays: 30,
  );

  test('a window past midnight belongs to the day it started', () {
    final at = DateTime(2026, 1, 6, 0, 10); // 12:10 AM, window opened 11:50 PM on the 5th
    expect(late.dayOf(at), DateTime(2026, 1, 5));
    expect(late.isActiveAt(at), isTrue);
    expect(late.isMissedOn(DateTime(2026, 1, 5), at), isFalse);
    final after = DateTime(2026, 1, 6, 0, 20);
    expect(late.dayOf(after), DateTime(2026, 1, 6));
    expect(late.isActiveAt(after), isFalse);
    expect(late.isMissedOn(DateTime(2026, 1, 5), after), isTrue);
  });
}
