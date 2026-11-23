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
            onPressed: () => Navigator.of(
              context,
            ).push(AppRoutes.fadeSlide(const HabitEditScreen())),
          ),
        ],
      ),
      body: provider.habits.isEmpty
          ? const Center(
              child: Text(
                'No habits yet.\nTap + to add one.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppConstants.textMuted),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
              children: [
                if (missing.isNotEmpty)
                  Pressable(
                    onTap: () => _fixNext(needsLock),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.orange.withOpacity(0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.orange,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Finish setup so habits can start on time: allow ${missing.join(', ')}. Tap to continue.',
                              style: const TextStyle(
                                color: AppConstants.textPrimary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (active.isNotEmpty) const _Label('ACTIVE CHALLENGES'),
                for (final h in active) _HabitCard(habit: h),
                if (archived.isNotEmpty) const _Label('COMPLETED JOURNEYS'),
                for (final h in archived) _HabitCard(habit: h),
              ],
            ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
    child: Text(
      text,
      style: const TextStyle(
        color: AppConstants.textMuted,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.5,
      ),
    ),
  );
}

class _HabitCard extends StatelessWidget {
  final Habit habit;
  const _HabitCard({required this.habit});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final done = habit.isCompletedOn(now);
    final failed = habit.isFailedOn(now);
    final active =
        habit.isActiveAt(now) && !done && !failed && !habit.isArchivedAt(now);
    final (status, color) = active
        ? ('NOW', AppConstants.successGreen)
        : done
        ? ('DONE', AppConstants.primaryAccent)
        : failed
        ? ('MISSED', Colors.redAccent)
        : ('', AppConstants.textMuted);
    final time = DateFormat(
      'h:mm a',
    ).format(DateTime(2000, 1, 1, habit.startHour, habit.startMinute));

    return Pressable(
      onTap: () => Navigator.of(
        context,
      ).push(AppRoutes.fadeSlide(HabitEditScreen(habit: habit))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppConstants.cardColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: active
                ? AppConstants.primaryAccent.withOpacity(0.5)
                : AppConstants.borderColor,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        habit.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppConstants.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$time · ${habit.durationMinutes} min${status.isEmpty ? '' : '  ·  $status'}',
                        style: TextStyle(
                          color: status.isEmpty
                              ? AppConstants.textMuted
                              : color,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.local_fire_department_rounded,
                        size: 16,
                        color: Colors.orange,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${habit.currentStreak(now)}',
                        style: const TextStyle(
                          color: Colors.orange,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            HabitHistoryGrid(habit: habit),
          ],
        ),
      ),
    );
  }
}

/// One cell per challenge day, 7 per row: green done, red missed, outlined today.
class HabitHistoryGrid extends StatelessWidget {
  final Habit habit;
  const HabitHistoryGrid({super.key, required this.habit});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = Habit.dateOnly(now);
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (var i = 0; i < habit.targetDays; i++)
          Builder(
            builder: (_) {
              final s = habit.startDate;
              final d = DateTime(
                s.year,
                s.month,
                s.day + i,
              ); // calendar math, DST-safe
              final isToday = d == today;
              final color = habit.isCompletedOn(d)
                  ? AppConstants.successGreen
                  : habit.isMissedOn(d, now)
                  ? Colors.redAccent.withOpacity(0.55)
                  : isToday
                  ? AppConstants.primaryAccent.withOpacity(0.2)
                  : AppConstants.borderColor.withOpacity(0.6);
              return Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                  border: isToday
                      ? Border.all(
                          color: AppConstants.primaryAccent,
                          width: 1.2,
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
