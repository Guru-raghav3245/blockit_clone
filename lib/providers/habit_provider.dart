import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../core/utils/platform_channel_helper.dart';
import '../models/habit.dart';
import '../services/cloud_sync_service.dart';
import '../services/local_storage_service.dart';

class HabitProvider extends ChangeNotifier {
  List<Habit> habits = [];

  Future<void> load() async {
    habits = await LocalStorageService.getHabits()
      ..sort((a, b) => a.startMinuteOfDay.compareTo(b.startMinuteOfDay));
    notifyListeners();
    _rescheduleAlarms();
  }

  /// Picks up days marked from the notification "Done" action while the app was in the
  /// background, and pushes them to the cloud.
  /// Native already re-armed the alarms when it wrote the change, so no reschedule here.
  Future<void> reload() async {
    final before = _encoded;
    habits = await LocalStorageService.getHabits()
      ..sort((a, b) => a.startMinuteOfDay.compareTo(b.startMinuteOfDay));
    notifyListeners();
    if (_encoded != before) _push();
  }

  String get _encoded => jsonEncode(habits.map((h) => h.toJson()).toList());

  List<Habit> get active {
    final now = DateTime.now();
    return habits.where((h) => !h.isArchivedAt(now)).toList();
  }

  List<Habit> get archived {
    final now = DateTime.now();
    return habits.where((h) => h.isArchivedAt(now)).toList();
  }

  /// First habit whose window is open now and hasn't been completed or given up today.
  Habit? dueHabit(DateTime now) {
    for (final h in active) {
      final d = h.dayOf(now);
      if (h.isActiveAt(now) && !h.isCompletedOn(d) && !h.isFailedOn(d))
        return h;
    }
    return null;
  }

  /// Next moment a window opens or the current one closes (for the foreground timer).
  DateTime? nextBoundary(DateTime now) {
    DateTime? next;
    for (final h in active) {
      for (final offset in const [-1, 0, 1]) {
        final d = Habit.dateOnly(now).add(Duration(days: offset));
        if (h.isCompletedOn(d) || h.isFailedOn(d)) continue;
        for (final t in [h.windowStart(d), h.windowEnd(d)]) {
          if (t.isAfter(now) && (next == null || t.isBefore(next))) next = t;
        }
      }
    }
    return next;
  }

  /// Overlap check on a 24h circle so windows crossing midnight are handled.
  Habit? conflictFor(int startMinuteOfDay, int duration, {String? ignoreId}) {
    for (final h in active) {
      if (h.id == ignoreId) continue;
      for (final shift in const [-1440, 0, 1440]) {
        final hs = h.startMinuteOfDay + shift;
        if (startMinuteOfDay < hs + h.durationMinutes &&
            startMinuteOfDay + duration > hs) {
          return h;
        }
      }
    }
    return null;
  }

  Future<void> add(Habit h) => _commit([...habits, h]);

  Future<void> update(Habit h) =>
      _commit([for (final x in habits) x.id == h.id ? h : x]);

  Future<void> delete(String id) async {
    PlatformChannelHelper.cancelHabitAlarm(id);
    await _commit(habits.where((h) => h.id != id).toList());
  }

  /// [startedAt] is when the habit's session started; it picks the day the window belongs to
  /// (a session ending at 12:20 AM for an 11:50 PM habit counts for the day before).
  Future<void> markDone(String id, DateTime startedAt) =>
      _markDay(id, startedAt, done: true);

  Future<void> markFailed(String id, DateTime startedAt) =>
      _markDay(id, startedAt, done: false);

  Future<void> _markDay(String id, DateTime startedAt, {required bool done}) {
    return _commit([
      for (final h in habits)
        if (h.id != id)
          h
        else
          _withDay(h, Habit.dayKey(h.dayOf(startedAt)), done),
    ]);
  }

  /// In-app tick/untick for the habit's current day (same day the widget's Done button marks).
  Future<void> toggleDone(String id, DateTime now) => _commit([
    for (final h in habits)
      if (h.id != id) h else _toggled(h, Habit.dayKey(h.dayOf(now))),
  ]);

  static Habit _toggled(Habit h, String key) {
    final wasDone = h.completedDays.contains(key);
    return h.copyWith(
      completedDays: wasDone
          ? (h.completedDays.toSet()..remove(key))
          : {...h.completedDays, key},
      failedDays: wasDone ? null : (h.failedDays.toSet()..remove(key)),
    );
  }

  static Habit _withDay(Habit h, String key, bool done) => h.copyWith(
    completedDays: done ? {...h.completedDays, key} : null,
    failedDays: done ? null : {...h.failedDays, key},
  );

  Future<void> _commit(List<Habit> next) async {
    habits = next
      ..sort((a, b) => a.startMinuteOfDay.compareTo(b.startMinuteOfDay));
    notifyListeners();
    await LocalStorageService.saveHabits(habits);
    _rescheduleAlarms();
    _push();
  }

  // Alarms are armed natively from the saved JSON, so they also roll forward daily and
  // survive reboots without the app being open.
  void _rescheduleAlarms() => PlatformChannelHelper.rescheduleHabitAlarms();

  void _push() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      CloudSyncService.pushHabits(
        user.uid,
        habits.map((h) => h.toJson()).toList(),
      );
    }
  }

  /// Merge cloud and local by id, unioning the per-day sets, then push the result back.
  Future<void> syncWithCloud(String uid) async {
    final cloud = await CloudSyncService.pullFromCloud(uid);
    final byId = {for (final h in habits) h.id: h};
    for (final raw in (cloud?['habits'] as List? ?? const [])) {
      final c = Habit.fromJson(Map<String, dynamic>.from(raw));
      final l = byId[c.id];
      byId[c.id] = l == null
          ? c
          : l.copyWith(
              completedDays: {...l.completedDays, ...c.completedDays},
              failedDays: {...l.failedDays, ...c.failedDays},
            );
    }
    await _commit(byId.values.toList());
  }

  Future<void> clearLocal() async {
    for (final h in habits) {
      PlatformChannelHelper.cancelHabitAlarm(h.id);
    }
    habits = [];
    notifyListeners();
    await LocalStorageService.saveHabits(habits);
  }
}
