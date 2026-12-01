import 'package:home_widget/home_widget.dart';

/// Managed entirely natively in Kotlin to provide sub-millisecond updates
@pragma('vm:entry-point')
Future<void> homeWidgetBackgroundCallback(Uri? uri) async {
  // Left active as an open hook for interactive updates if expanding features later
  return;
}

class WidgetHelper {
  static const String androidWidgetName = 'TimerWidgetProvider';
  static const String keyDuration = 'widget_selected_duration';

  /// Live session on the Focus widget: start/end as epoch-ms strings (0 = none / open-ended).
  /// Strings because small ints arrive natively as Integer and large ones as Long.
  static Future<void> updateSession(DateTime? start, DateTime? end) async {
    await HomeWidget.saveWidgetData<String>(
      'session_start_ms',
      '${start?.millisecondsSinceEpoch ?? 0}',
    );
    await HomeWidget.saveWidgetData<String>(
      'session_end_ms',
      '${end?.millisecondsSinceEpoch ?? 0}',
    );
    await HomeWidget.updateWidget(
      androidName: androidWidgetName,
      qualifiedAndroidName: 'com.example.blockit_clone.TimerWidgetProvider',
    );
  }

  /// Synchronizes the active application selected duration with the home screen widget view
  static Future<void> updateWidgetDuration(int minutes) async {
    await HomeWidget.saveWidgetData<int>(keyDuration, minutes);
    await HomeWidget.updateWidget(
      androidName: androidWidgetName,
      qualifiedAndroidName: 'com.example.blockit_clone.TimerWidgetProvider',
    );
  }
}
