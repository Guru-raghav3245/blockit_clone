import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/app_routes.dart';
import '../../core/widgets/motion.dart';
import '../../models/habit.dart';
import '../../providers/habit_provider.dart';
import '../../core/utils/platform_channel_helper.dart';
import 'habit_edit_screen.dart';
import 'habit_ui.dart';

class HabitsScreen extends StatefulWidget {
  const HabitsScreen({super.key});

  @override
  State<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends State<HabitsScreen>
    with WidgetsBindingObserver {
  bool _notifications = true, _overlay = true, _accessibility = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    final n = await PlatformChannelHelper.isPostNotificationsGranted();
    final o = await PlatformChannelHelper.isOverlayGranted();
    final a = await PlatformChannelHelper.isAccessibilityServiceEnabled();
    if (mounted) {
      setState(() {
        _notifications = n;
        _overlay = o;
        _accessibility = a;
      });
    }
  }

  // Opens the first missing permission; the banner refreshes when the user returns.
  Future<void> _fixNext(bool needsLock) async {
    if (!_notifications) {
      await PlatformChannelHelper.requestPostNotifications();
      await Future.delayed(const Duration(seconds: 1));
      _refreshPermissions();
    } else if (needsLock && !_overlay) {
      await PlatformChannelHelper.openOverlaySettings();
    } else if (needsLock && !_accessibility) {
      await PlatformChannelHelper.openAccessibilitySettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HabitProvider>();
    final active = provider.active;
    final archived = provider.archived;
    final needsLock = provider.habits.any((h) => h.lockEnabled);
    final missing = [
      if (!_notifications) 'notifications',
      if (needsLock && !_overlay) 'display over other apps',
      if (needsLock && !_accessibility) 'accessibility service',
    ];

    var i = 0; // stagger index
    Widget fade(Widget w) => FadeSlideIn(index: i++, child: w);

    return Scaffold(
      backgroundColor: AppConstants.backgroundColor,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('HABITS'),
        actions: [
          IconButton(
            tooltip: 'Add habit',
            icon: const Icon(
              Icons.add_rounded,
              color: AppConstants.primaryAccent,
            ),
            onPressed: () => _openEditor(context),
          ),
        ],
      ),
      body: provider.habits.isEmpty
          ? _EmptyState(onAdd: () => _openEditor(context))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
              children: [
                if (missing.isNotEmpty)
                  fade(
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: HabitCardBox(
                        onTap: () => _fixNext(needsLock),
                        borderColor: AppConstants.primaryAccent.withOpacity(
                          0.4,
                        ),
                        child: HabitTileRow(
                          icon: Icons.notifications_active_rounded,
                          title: 'Finish setup',
                          subtitle:
                              'Allow ${missing.join(', ')} so habits start on time.',
                          trailing: const HabitPill(
                            'Enable',
                            color: AppConstants.primaryAccent,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (active.isNotEmpty) ...[
                  fade(const HabitSectionLabel('TODAY')),
                  fade(_TodaySummary(habits: active)),
                  fade(const HabitSectionLabel('ACTIVE CHALLENGES')),
                  for (final h in active) fade(_HabitCard(habit: h)),
                ],
                if (archived.isNotEmpty) ...[
                  fade(const HabitSectionLabel('COMPLETED JOURNEYS')),
                  for (final h in archived) fade(_HabitCard(habit: h)),
                ],
              ],
            ),
    );
  }

  void _openEditor(BuildContext context, [Habit? habit]) => Navigator.of(
    context,
  ).push(AppRoutes.fadeSlide(HabitEditScreen(habit: habit)));
}

/// "2 of 3 done today" with a progress bar and the next habit, like the Stats cards.
class _TodaySummary extends StatelessWidget {
  final List<Habit> habits;
  const _TodaySummary({required this.habits});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final done = habits.where((h) => h.isCompletedOn(now)).length;
    final pending =
        habits
            .where(
              (h) =>
                  !h.isCompletedOn(h.dayOf(now)) &&
                  !h.isFailedOn(h.dayOf(now)) &&
                  h.windowEnd(h.dayOf(now)).isAfter(now),
            )
            .toList()
          ..sort((a, b) => a.startMinuteOfDay.compareTo(b.startMinuteOfDay));
    final next = pending.isEmpty ? null : pending.first;
    final big = const TextStyle(
      fontSize: 36,
      fontWeight: FontWeight.w900,
      color: AppConstants.primaryAccent,
      height: 1,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    return HabitCardBox(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CountUp(
                value: done,
                builder: (v) => Text('$v', style: big),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 4),
                child: Text(
                  '/ ${habits.length} done',
                  style: TextStyle(
                    fontSize: 16,
                    color: AppConstants.primaryAccent.withOpacity(0.7),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: habits.isEmpty ? 0 : done / habits.length),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 8,
                backgroundColor: AppConstants.borderColor,
                color: AppConstants.primaryAccent,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            next == null
                ? done == habits.length
                      ? 'All habits done for today'
                      : 'Nothing else scheduled today'
                : next.isActiveAt(now)
                ? '${next.name} is on now'
                : 'Next: ${next.name} at ${_fmtTime(next)}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppConstants.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

String _fmtTime(Habit h) => DateFormat(
  'h:mm a',
).format(DateTime(2000, 1, 1, h.startHour, h.startMinute));

class _HabitCard extends StatelessWidget {
  final Habit habit;
  const _HabitCard({required this.habit});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final archived = habit.isArchivedAt(now);
    final today = habit.dayOf(now); // the day a past-midnight window belongs to
    final done = habit.isCompletedOn(today);
    final failed = habit.isMissedOn(today, now);
    final live = habit.isActiveAt(now) && !done && !failed && !archived;
    final day = (Habit.dateOnly(now).difference(habit.startDate).inDays + 1)
        .clamp(1, habit.targetDays);
    final (String? status, Color color) = archived
        ? (null, AppConstants.textMuted)
        : live
        ? ('NOW', AppConstants.successGreen)
        : done
        ? ('DONE', AppConstants.successGreen)
        : failed
        ? ('MISSED', Colors.redAccent)
        : (null, AppConstants.textMuted);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: HabitCardBox(
        onTap: () => Navigator.of(
          context,
        ).push(AppRoutes.fadeSlide(HabitEditScreen(habit: habit))),
        borderColor: live ? AppConstants.successGreen.withOpacity(0.4) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HabitTileRow(
              icon: done
                  ? Icons.check_rounded
                  : habit.lockEnabled
                  ? Icons.lock_clock_rounded
                  : Icons.timer_outlined,
              on: !archived,
              title: habit.name,
              subtitle: '${_fmtTime(habit)} · ${habit.durationMinutes} min',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!archived && (done || !failed))
                    IconButton(
                      tooltip: done ? 'Mark not done' : 'Mark done',
                      icon: Icon(
                        done
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: done
                            ? AppConstants.successGreen
                            : AppConstants.textMuted,
                      ),
                      onPressed: () => context.read<HabitProvider>().toggleDone(
                        habit.id,
                        DateTime.now(),
                      ),
                    ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      HabitPill(
                        '${habit.currentStreak(now)}',
                        color: AppConstants.primaryAccent,
                        icon: Icons.local_fire_department_rounded,
                      ),
                      if (status != null) ...[
                        const SizedBox(height: 6),
                        HabitPill(status, color: color),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              archived
                  ? '${habit.targetDays} DAYS'
                  : 'DAY $day OF ${habit.targetDays}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppConstants.textMuted,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 10),
            HabitHistoryGrid(habit: habit),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) => Center(
    child: FadeSlideIn(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppConstants.cardColor,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.checklist_rounded,
              size: 32,
              color: AppConstants.textMuted,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'No habits yet',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppConstants.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pick a daily time and build a streak,\none focus session at a time.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: AppConstants.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          Pressable(
            onTap: onAdd,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              decoration: BoxDecoration(
                color: AppConstants.primaryAccent,
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Text(
                'Add a habit',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppConstants.textDark,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// One cell per challenge day, wrapping: green done, red missed, outlined today.
class HabitHistoryGrid extends StatelessWidget {
  final Habit habit;
  const HabitHistoryGrid({super.key, required this.habit});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = Habit.dateOnly(now);
    final s = habit.startDate;
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: [
        for (var i = 0; i < habit.targetDays; i++)
          Builder(
            builder: (_) {
              final d = DateTime(s.year, s.month, s.day + i); // DST-safe
              final isToday = d == today;
              final color = habit.isCompletedOn(d)
                  ? AppConstants.successGreen
                  : habit.isMissedOn(d, now)
                  ? Colors.redAccent.withOpacity(0.5)
                  : isToday
                  ? AppConstants.primaryAccent.withOpacity(0.2)
                  : AppConstants.borderColor.withOpacity(0.7);
              return Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                  border: isToday
                      ? Border.all(
                          color: AppConstants.primaryAccent,
                          width: 1.5,
                        )
                      : null,
                ),
              );
            },
          ),
      ],
    );
  }
}
