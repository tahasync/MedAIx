/// [SettingsRepository] backed by SharedPreferences.
library;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/settings/data/settings_repository.dart';

class PrefsSettingsRepository implements SettingsRepository {
  PrefsSettingsRepository([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  static const String _theme = 'theme_mode';
  static const String _remMeds = 'reminder_medicines';
  static const String _remWater = 'reminder_water';
  static const String _remFollowUp = 'reminder_follow_up';
  static const String _remMovement = 'reminder_movement';
  static const String _remSleep = 'reminder_sleep';
  static const String _remWaterInterval = 'reminder_water_interval';
  static const String _remMovementHour = 'reminder_movement_hour';
  static const String _remSleepHour = 'reminder_sleep_hour';
  static const String _onboardingSeen = 'onboarding_seen';
  static const String _hapticsEnabled = 'haptics_enabled';

  @override
  Future<ThemeMode> loadThemeMode() async {
    final String? raw = await _prefs.getString(_theme);
    return ThemeMode.values.firstWhere(
      (m) => m.name == raw,
      orElse: () => ThemeMode.system,
    );
  }

  @override
  Future<void> saveThemeMode(ThemeMode mode) =>
      _prefs.setString(_theme, mode.name);

  @override
  Future<ReminderSettings> loadReminders() async {
    const ReminderSettings d = ReminderSettings();
    return ReminderSettings(
      medicines: await _prefs.getBool(_remMeds) ?? d.medicines,
      water: await _prefs.getBool(_remWater) ?? d.water,
      followUp: await _prefs.getBool(_remFollowUp) ?? d.followUp,
      movement: await _prefs.getBool(_remMovement) ?? d.movement,
      sleep: await _prefs.getBool(_remSleep) ?? d.sleep,
      waterIntervalHours: await _prefs.getInt(_remWaterInterval) ?? d.waterIntervalHours,
      movementHour: await _prefs.getInt(_remMovementHour) ?? d.movementHour,
      sleepHour: await _prefs.getInt(_remSleepHour) ?? d.sleepHour,
    );
  }

  @override
  Future<void> saveReminders(ReminderSettings s) async {
    await _prefs.setBool(_remMeds, s.medicines);
    await _prefs.setBool(_remWater, s.water);
    await _prefs.setBool(_remFollowUp, s.followUp);
    await _prefs.setBool(_remMovement, s.movement);
    await _prefs.setBool(_remSleep, s.sleep);
    await _prefs.setInt(_remWaterInterval, s.waterIntervalHours);
    await _prefs.setInt(_remMovementHour, s.movementHour);
    await _prefs.setInt(_remSleepHour, s.sleepHour);
  }

  @override
  Future<bool> loadOnboardingSeen() async =>
      await _prefs.getBool(_onboardingSeen) ?? false;

  @override
  Future<void> saveOnboardingSeen(bool seen) =>
      _prefs.setBool(_onboardingSeen, seen);

  @override
  Future<bool> loadHapticsEnabled() async =>
      await _prefs.getBool(_hapticsEnabled) ?? true;

  @override
  Future<void> saveHapticsEnabled(bool enabled) =>
      _prefs.setBool(_hapticsEnabled, enabled);
}
