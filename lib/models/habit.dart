/// A daily time-windowed habit ("Yoga 6:30 AM for 20 min") run as an N-day challenge.
/// Completion and failure are stored per day (yyyy-MM-dd) so both survive app restarts.
class Habit {
  final String id;
  final String name;
  final int startHour;
  final int startMinute;
  final int durationMinutes;
  final DateTime startDate; // date-only
  final int targetDays;
  final bool autoStart; // alarm opens Blockit and starts the session; notifications are always on
  final bool lockEnabled; // false = soft timer, no app-blocking lock
  final bool
  blockReels; // turn the Instagram Reels blocker on during the session
  final Set<String> completedDays;
  final Set<String> failedDays;

  Habit({
    required this.id,
    required this.name,
    required this.startHour,
    required this.startMinute,
    required this.durationMinutes,
    required this.startDate,
    required this.targetDays,
    this.autoStart = true,
    this.lockEnabled = true,
    this.blockReels = false,
    Set<String>? completedDays,
    Set<String>? failedDays,
  }) : completedDays = completedDays ?? {},
       failedDays = failedDays ?? {};

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  // Whole days since epoch, DST-safe (computed in UTC).
  static int _epochDay(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

  static int _keyToEpochDay(String k) => _epochDay(DateTime.parse(k));

  int get startMinuteOfDay => startHour * 60 + startMinute;

  DateTime windowStart(DateTime day) =>
      DateTime(day.year, day.month, day.day, startHour, startMinute);

  DateTime windowEnd(DateTime day) =>
      windowStart(day).add(Duration(minutes: durationMinutes));

  /// The day whose window is open now or last opened. A window running past midnight
  /// (11:50 PM for 30 min) still belongs to the day it started until it closes at 12:20 AM.
  DateTime dayOf(DateTime now) {
    final yesterday = dateOnly(now).subtract(const Duration(days: 1));
    return now.isBefore(windowEnd(yesterday)) ? yesterday : dateOnly(now);
  }

  bool isActiveAt(DateTime now) {
    final d = dayOf(now);
    return !now.isBefore(windowStart(d)) && now.isBefore(windowEnd(d));
  }

  bool isCompletedOn(DateTime d) => completedDays.contains(dayKey(d));
  bool isFailedOn(DateTime d) => failedDays.contains(dayKey(d));

  /// Not completed, and either given up or its window has closed.
  bool isMissedOn(DateTime d, DateTime now) =>
      !isCompletedOn(d) && (isFailedOn(d) || !now.isBefore(windowEnd(d)));

  /// Ends the day before `startDate + targetDays` begins.
  bool isArchivedAt(DateTime now) =>
      _epochDay(now) >= _epochDay(startDate) + targetDays;

  /// Consecutive completed days ending today; today not being done yet doesn't break it.
  int currentStreak(DateTime now) {
    final done = completedDays.map(_keyToEpochDay).toSet();
    var d = _epochDay(now);
    if (!done.contains(d)) d--;
    var n = 0;
    while (done.contains(d)) {
      n++;
      d--;
    }
    return n;
  }

  int get longestStreak {
    final days = completedDays.map(_keyToEpochDay).toList()..sort();
    var best = 0, run = 0, prev = -1 << 30;
    for (final d in days) {
      run = d == prev + 1 ? run + 1 : 1;
      if (run > best) best = run;
      prev = d;
    }
    return best;
  }

  Habit copyWith({
    String? name,
    int? startHour,
    int? startMinute,
    int? durationMinutes,
    int? targetDays,
    bool? autoStart,
    bool? lockEnabled,
    bool? blockReels,
    Set<String>? completedDays,
    Set<String>? failedDays,
  }) => Habit(
    id: id,
    name: name ?? this.name,
    startHour: startHour ?? this.startHour,
    startMinute: startMinute ?? this.startMinute,
    durationMinutes: durationMinutes ?? this.durationMinutes,
    startDate: startDate,
    targetDays: targetDays ?? this.targetDays,
    autoStart: autoStart ?? this.autoStart,
    lockEnabled: lockEnabled ?? this.lockEnabled,
    blockReels: blockReels ?? this.blockReels,
    completedDays: completedDays ?? this.completedDays,
    failedDays: failedDays ?? this.failedDays,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'startHour': startHour,
    'startMinute': startMinute,
    'durationMinutes': durationMinutes,
    'startDate': dayKey(startDate),
    'targetDays': targetDays,
    'autoStart': autoStart,
    'lockEnabled': lockEnabled,
    'blockReels': blockReels,
    'completedDays': completedDays.toList(),
    'failedDays': failedDays.toList(),
  };

  factory Habit.fromJson(Map<String, dynamic> j) => Habit(
    id: j['id'],
    name: j['name'],
    startHour: j['startHour'],
    startMinute: j['startMinute'],
    durationMinutes: j['durationMinutes'],
    startDate: DateTime.parse(j['startDate']),
    targetDays: j['targetDays'] ?? 30,
    // Older saves only have reminderEnabled, which also gated auto-start.
    autoStart: j['autoStart'] ?? j['reminderEnabled'] ?? true,
    lockEnabled: j['lockEnabled'] ?? true,
    blockReels: j['blockReels'] ?? false,
    completedDays: Set<String>.from(j['completedDays'] ?? const []),
    failedDays: Set<String>.from(j['failedDays'] ?? const []),
  );
}
