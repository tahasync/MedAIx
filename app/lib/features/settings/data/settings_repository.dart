/// Device-local preferences: theme mode and reminder switches. Persisted in
/// SharedPreferences; the fake keeps them in memory for tests.
library;

import 'package:material_ui/material_ui.dart';

class ReminderSettings {
  const ReminderSettings({
    this.medicines = true,
    this.water = true,
    this.followUp = false,
    this.movement = false,
    this.sleep = false,
    this.waterIntervalHours = 2,
    this.movementHour = 16,
    this.sleepHour = 21,
  });

  final bool medicines;
  final bool water;
  final bool followUp;
  final bool movement;
  final bool sleep;
  final int waterIntervalHours;
  final int movementHour;
  final int sleepHour;

  ReminderSettings copyWith({
    bool? medicines,
    bool? water,
    bool? followUp,
    bool? movement,
    bool? sleep,
    int? waterIntervalHours,
    int? movementHour,
    int? sleepHour,
  }) {
    return ReminderSettings(
      medicines: medicines ?? this.medicines,
      water: water ?? this.water,
      followUp: followUp ?? this.followUp,
      movement: movement ?? this.movement,
      sleep: sleep ?? this.sleep,
      waterIntervalHours: waterIntervalHours ?? this.waterIntervalHours,
      movementHour: movementHour ?? this.movementHour,
      sleepHour: sleepHour ?? this.sleepHour,
    );
  }
}

abstract class SettingsRepository {
  Future<ThemeMode> loadThemeMode();

  Future<void> saveThemeMode(ThemeMode mode);

  Future<ReminderSettings> loadReminders();

  Future<void> saveReminders(ReminderSettings settings);

  /// True once onboarding has been skipped or finished on this device, so
  /// "Skip for now" is remembered even before the profile is saved.
  Future<bool> loadOnboardingSeen();

  Future<void> saveOnboardingSeen(bool seen);

  Future<bool> loadHapticsEnabled();

  Future<void> saveHapticsEnabled(bool enabled);
}
