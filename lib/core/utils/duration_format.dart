// Stats durations: minutes under an hour ("45m"), otherwise hours with one decimal
// when not whole ("2h", "1.5h").

/// Hours rounded to tenths, e.g. 90 min -> 15.
int hourTenths(int minutes) => (minutes / 6).round();

/// 15 -> "1.5", 20 -> "2".
String tenthsLabel(int tenths) =>
    tenths % 10 == 0 ? '${tenths ~/ 10}' : '${tenths ~/ 10}.${tenths % 10}';

/// (number, unit): (45, "m") or ("1.5", "h").
(String, String) durationParts(int minutes) => minutes < 60
    ? ('$minutes', 'm')
    : (tenthsLabel(hourTenths(minutes)), 'h');

/// "45m", "2h", "1.5h".
String formatDuration(int minutes) {
  final (n, u) = durationParts(minutes);
  return '$n$u';
}

/// "1 minute", "45 minutes", "1 hour", "1.5 hours".
String formatDurationLong(int minutes) {
  if (minutes < 60) return '$minutes ${minutes == 1 ? 'minute' : 'minutes'}';
  final t = hourTenths(minutes);
  return '${tenthsLabel(t)} ${t == 10 ? 'hour' : 'hours'}';
}
