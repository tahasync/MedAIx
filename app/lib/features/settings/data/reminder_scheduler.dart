import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'settings_repository.dart';
import '../../wellness/data/fasting_store.dart';

List<int> hydrationReminderMinutes(
  ReminderSettings settings, {
  FastingPreferences? fasting,
}) {
  if (!settings.water) return const <int>[];
  if (fasting?.enabled == true && fasting!.hasTimes) {
    return <int>[
      (fasting.startMinutes! - 30).clamp(0, 1439),
      (fasting.endMinutes! + 30) % 1440,
    ];
  }
  final int interval = settings.waterIntervalHours.clamp(1, 6);
  return <int>[for (int hour = 9; hour <= 21; hour += interval) hour * 60];
}

/// Device-local, deterministic reminder scheduling. IDs are stable so saving
/// settings replaces old schedules instead of accumulating notifications.
class ReminderScheduler {
  ReminderScheduler({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    final info = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(info.identifier));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _initialized = true;
  }

  Future<void> sync(
    ReminderSettings settings, {
    FastingPreferences? fasting,
  }) async {
    await _ensureInitialized();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.requestNotificationsPermission();
    await _plugin.cancelAll();
    if (settings.water) {
      final times = hydrationReminderMinutes(settings, fasting: fasting);
      for (int index = 0; index < times.length; index++) {
        final int minute = times[index];
        final bool fastingSchedule =
            fasting?.enabled == true && fasting!.hasTimes;
        await _daily(
          100 + index,
          minute ~/ 60,
          minute % 60,
          fastingSchedule
              ? (index == 0
                    ? 'Hydrate before your fast'
                    : 'Hydrate after your fast')
              : 'Time for water',
          fastingSchedule
              ? (index == 0
                    ? 'Have water before your fasting window begins.'
                    : 'Your fasting window has ended. Drink when you are ready.')
              : 'Have a glass of water when it suits you.',
        );
      }
    }
    if (settings.movement) {
      await _daily(
        201,
        settings.movementHour.clamp(6, 22),
        0,
        'Take a movement break',
        'A short walk or stretch counts.',
      );
    }
    if (settings.sleep) {
      await _daily(
        202,
        settings.sleepHour.clamp(18, 23),
        0,
        'Wind down for sleep',
        'A steady bedtime can support your routine.',
      );
    }
    if (settings.medicines) {
      await _daily(
        203,
        8,
        0,
        'Medicine reminder',
        'Check your medication plan.',
      );
    }
  }

  Future<void> _daily(int id, int hour, int minute, String title, String body) {
    var at = tz.TZDateTime(
      tz.local,
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
      hour,
      minute,
    );
    if (!at.isAfter(tz.TZDateTime.now(tz.local))) {
      at = at.add(const Duration(days: 1));
    }
    return _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: at,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'medaix_reminders',
          'Wellness reminders',
          channelDescription: 'Hydration, movement, and sleep reminders',
          importance: Importance.defaultImportance,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  Future<void> showGoalComplete(String goal) async {
    await _ensureInitialized();
    await _plugin.show(
      id: 900,
      title: 'Daily goal complete',
      body: 'You reached your $goal goal today.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'medaix_reminders',
          'Wellness reminders',
        ),
      ),
    );
  }
}
