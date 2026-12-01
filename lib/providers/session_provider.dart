import 'package:flutter/material.dart';
import 'dart:async';
import '../core/utils/haptics.dart';
import '../core/utils/platform_channel_helper.dart';
import '../core/utils/widget_helper.dart';
import '../models/freedom_session.dart';
import 'stats_provider.dart';
import 'habit_provider.dart';
import 'package:provider/provider.dart';
import '../features/active_session/active_session_screen.dart';
import '../features/active_session/session_complete_screen.dart';

enum SessionStartResult { success, alreadyActive, lockTaskFailed }

class SessionProvider extends ChangeNotifier {
  Timer? _timer;
  int _remainingSeconds = 0;
  bool _isSessionActive = false;
  bool _isLocking = false;
  int _currentSessionDuration = 0;
  String? _habitId; // set when the session was started by a habit window
  bool?
  _reelsWasEnabled; // Reels blocker state to restore after a habit session that forced it on

  // New absolute time trackers to fix background clock throttling
  DateTime? _sessionStartTime;
  DateTime? _sessionEndTime;

  // Callback registered by ActiveSessionScreen to un-dim before session ends
  VoidCallback? onUndimRequested;

  // NEW: Precise widget state tracking properties
  int? _pendingWidgetDuration;
  bool _isHomeScreenActive = false;

  int get remainingSeconds => _remainingSeconds;
  bool get isSessionActive => _isSessionActive;
  bool get isLocking => _isLocking;
  // durationMinutes == 0 means no time limit: the timer counts up from start.
  bool get isOpenEnded => _isSessionActive && _sessionEndTime == null;
  DateTime? get sessionStartTime => _sessionStartTime; // Public getter for UI

  int? get pendingWidgetDuration => _pendingWidgetDuration;
  bool get isHomeScreenActive => _isHomeScreenActive;

  void setPendingWidgetDuration(int? duration) {
    _pendingWidgetDuration = duration;
    notifyListeners();
  }

  void clearPendingWidgetDuration() {
    _pendingWidgetDuration = null;
    notifyListeners();
  }

  void setHomeScreenActive(bool active) {
    _isHomeScreenActive = active;
    notifyListeners();
  }

  Future<SessionStartResult> startSession(
    int durationMinutes,
    BuildContext context, {
    String? habitId,
    bool lock = true,
    bool blockReels = false,
  }) async {
    if (_isSessionActive || _isLocking) return SessionStartResult.alreadyActive;

    _isLocking = true;
    notifyListeners();

    // Soft habit sessions skip the lock (and its permissions) entirely.
    final success = lock ? await PlatformChannelHelper.startLockTask() : true;
    if (success) {
      _currentSessionDuration = durationMinutes;
      _habitId = habitId;
      if (habitId != null) PlatformChannelHelper.cancelHabitNudge(habitId);
      if (blockReels) {
        _reelsWasEnabled = await PlatformChannelHelper.isReelsBlockingEnabled();
        await PlatformChannelHelper.enableReelsBlocking(true);
      }
      _sessionStartTime = DateTime.now();
      _sessionEndTime = durationMinutes > 0
          ? _sessionStartTime!.add(Duration(minutes: durationMinutes))
          : null;
      _remainingSeconds = durationMinutes * 60;
      _isSessionActive = true;
      _isLocking = false;
      notifyListeners();
      WidgetHelper.updateSession(_sessionStartTime, _sessionEndTime);

      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ActiveSessionScreen()),
      );
      _startTimer(context);
      return SessionStartResult.success;
    }

    _isLocking = false;
    notifyListeners();
    return SessionStartResult.lockTaskFailed;
  }

  void _startTimer(BuildContext context) {
    _timer?.cancel();
    // Run an evaluation step based on real-world system times
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_isSessionActive && _sessionStartTime != null) {
        final now = DateTime.now();
        if (_sessionEndTime == null) {
          _remainingSeconds = now.difference(_sessionStartTime!).inSeconds;
          notifyListeners();
        } else if (now.isBefore(_sessionEndTime!)) {
          // Calculate exact real remaining time regardless of any background CPU lag
          _remainingSeconds = _sessionEndTime!.difference(now).inSeconds;
          notifyListeners();
        } else {
          _endSession(context);
        }
      }
    });
  }

  Future<void> _restoreReels() async {
    final was = _reelsWasEnabled;
    _reelsWasEnabled = null;
    if (was != null) await PlatformChannelHelper.enableReelsBlocking(was);
  }

  // Ends an open-ended session as a normal completed one.
  void finishSession(BuildContext context) => _endSession(context);

  void _endSession(BuildContext context) async {
    _timer?.cancel();
    final actualDuration = isOpenEnded && _sessionStartTime != null
        ? DateTime.now().difference(_sessionStartTime!).inMinutes
        : _currentSessionDuration;

    _isSessionActive = false;
    _remainingSeconds = 0;
    _currentSessionDuration = 0;
    final habitId = _habitId;
    _habitId = null;
    final savedStartTime =
        _sessionStartTime ??
        DateTime.now().subtract(Duration(minutes: actualDuration));
    _sessionStartTime = null;
    _sessionEndTime = null;

    // Un-dim the screen first before doing anything else
    onUndimRequested?.call();

    await context.read<StatsProvider>().addSession(
      FreedomSession(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        durationMinutes: actualDuration,
        startTime: savedStartTime,
        usedParachute: false,
      ),
    );
    WidgetHelper.updateSession(null, null);
    if (habitId != null && context.mounted) {
      await context.read<HabitProvider>().markDone(habitId, savedStartTime);
    }

    await PlatformChannelHelper.wakeScreen();
    Haptics.heavy();

    // Small delay to let the wake + un-dim fully render before navigating
    await Future.delayed(const Duration(milliseconds: 500));

    await _restoreReels();
    await PlatformChannelHelper.stopLockTask();

    // Another brief pause to ensure lock task is released before pushing
    await Future.delayed(const Duration(milliseconds: 200));

    if (context.mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              SessionCompleteScreen(sessionDuration: actualDuration),
        ),
      );
    }

    notifyListeners();
  }

  Future<void> emergencyStop(BuildContext context) async {
    _timer?.cancel();

    // FIXED: Calculate the exact minutes focused up to this moment instead of gifting free minutes
    int actualMinutesFocused = 0;
    if (_sessionStartTime != null) {
      final elapsedSeconds = DateTime.now()
          .difference(_sessionStartTime!)
          .inSeconds;
      actualMinutesFocused = elapsedSeconds ~/ 60;
    }

    _isSessionActive = false;
    _remainingSeconds = 0;
    _currentSessionDuration = 0;
    final habitId = _habitId;
    _habitId = null;

    final savedStartTime = _sessionStartTime ?? DateTime.now();
    _sessionStartTime = null;
    _sessionEndTime = null;

    // Un-dim before stopping
    onUndimRequested?.call();

    await context.read<StatsProvider>().addSession(
      FreedomSession(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        durationMinutes:
            actualMinutesFocused, // Records only honest earned minutes
        startTime: savedStartTime,
        usedParachute: true,
      ),
    );
    WidgetHelper.updateSession(null, null);
    if (habitId != null && context.mounted) {
      await context.read<HabitProvider>().markFailed(habitId, savedStartTime);
    }

    await _restoreReels();
    await PlatformChannelHelper.stopLockTask();
    notifyListeners();
    Navigator.popUntil(context, (route) => route.isFirst);
  }
}
