import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_constants.dart';
import '../../models/habit.dart';

/// Month view of one habit: green done, red missed, outlined today, dim outside the challenge.
/// Hand-rolled to avoid adding a calendar dependency.
class HabitMonthCalendar extends StatefulWidget {
  final Habit habit;
  const HabitMonthCalendar({super.key, required this.habit});

  @override
  State<HabitMonthCalendar> createState() => _HabitMonthCalendarState();
}

class _HabitMonthCalendarState extends State<HabitMonthCalendar> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final h = widget.habit;
    final now = DateTime.now();
    final today = Habit.dateOnly(now);
    final s = h.startDate;
    final first = DateTime(s.year, s.month);
    final last = DateTime(s.year, s.month, s.day + h.targetDays - 1);
    final canPrev = _month.isAfter(first);
    final canNext = DateTime(_month.year, _month.month + 1).isBefore(last);
    final lead =
        DateTime(_month.year, _month.month).weekday % 7; // Sunday-first
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              onPressed: canPrev
                  ? () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1),
                    )
                  : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                DateFormat('MMMM yyyy').format(_month),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppConstants.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              onPressed: canNext
                  ? () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1),
                    )
                  : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Row(
          children: [
            for (final d in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
              Expanded(
                child: Center(
                  child: Text(
                    d,
                    style: const TextStyle(
                      color: AppConstants.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          children: [
            for (var i = 0; i < lead; i++) const SizedBox.shrink(),
            for (var d = 1; d <= days; d++)
              Builder(
                builder: (_) {
                  final date = DateTime(_month.year, _month.month, d);
                  final inRange =
                      !date.isBefore(Habit.dateOnly(s)) && !date.isAfter(last);
                  final done = h.isCompletedOn(date);
                  final missed = inRange && h.isMissedOn(date, now);
                  return Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: done
                          ? AppConstants.successGreen
                          : missed
                          ? Colors.redAccent.withOpacity(0.5)
                          : date == today
                          ? AppConstants.primaryAccent.withOpacity(0.15)
                          : null,
                      shape: BoxShape.circle,
                      border: date == today
                          ? Border.all(
                              color: AppConstants.primaryAccent,
                              width: 1.5,
                            )
                          : null,
                    ),
                    child: Text(
                      '$d',
                      style: TextStyle(
                        fontWeight: date == today || done
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: done || missed
                            ? Colors.white
                            : inRange
                            ? AppConstants.textSecondary
                            : AppConstants.textMuted.withOpacity(0.35),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}
