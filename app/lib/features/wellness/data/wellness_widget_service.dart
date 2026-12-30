import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../../data/api/api_client.dart';
import '../../../data/repositories.dart' show kApiBaseUrl;
import 'api_wellness_repository.dart';
import 'health_connect_repository.dart';
import 'wellness_repository.dart';

const String activeWellnessUserKey = 'wellness.v1.active-user-id';
const String wellnessWidgetDirtyKey = 'wellness.v1.widget-dirty';
const String healthConnectSyncTask = 'medaix_health_connect_sync';

class WellnessWidgetService {
  const WellnessWidgetService._();

  static Future<void> initialize() async {
    if (kIsWeb || !Platform.isAndroid) return;
    await HomeWidget.registerInteractivityCallback(
      wellnessWidgetBackgroundCallback,
    );
    await Workmanager().initialize(wellnessWorkmanagerDispatcher);
  }

  static Future<void> setActiveUserId(String? userId) async {
    if (kIsWeb || !Platform.isAndroid) return;
    await SharedPreferencesAsync().setString(
      activeWellnessUserKey,
      userId ?? '',
    );
  }

  static Future<void> markDirty() async {
    if (kIsWeb || !Platform.isAndroid) return;
    await SharedPreferencesAsync().setBool(wellnessWidgetDirtyKey, true);
  }

  static Future<void> clearDirty() async {
    if (kIsWeb || !Platform.isAndroid) return;
    await SharedPreferencesAsync().setBool(wellnessWidgetDirtyKey, false);
  }

  static Future<void> refresh(WellnessDay day, {String? sourceLabel}) async {
    if (kIsWeb || !Platform.isAndroid) return;
    final Map<String, Object> snapshot = wellnessWidgetSnapshot(
      day,
      sourceLabel: sourceLabel,
    );
    for (final MapEntry<String, Object> entry in snapshot.entries) {
      await HomeWidget.saveWidgetData<Object>(entry.key, entry.value);
    }
    await Future.wait(<Future<bool?>>[
      HomeWidget.updateWidget(name: 'MedAIxQuickHydrationWidgetProvider'),
      HomeWidget.updateWidget(name: 'MedAIxWellnessHubWidgetProvider'),
    ]);
  }

  static Future<void> scheduleHealthSync(bool enabled) async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (!enabled) {
      await Workmanager().cancelByUniqueName(healthConnectSyncTask);
      return;
    }
    await Workmanager().registerPeriodicTask(
      healthConnectSyncTask,
      healthConnectSyncTask,
      frequency: const Duration(hours: 1),
      constraints: Constraints(requiresBatteryNotLow: true),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
    );
  }
}

Map<String, Object> wellnessWidgetSnapshot(
  WellnessDay day, {
  String? sourceLabel,
}) => <String, Object>{
  'waterMl': day.waterMl,
  'waterGoalMl': day.waterGoalMl ?? 0,
  'steps': day.steps,
  'stepsGoal': day.stepGoal,
  'sleepMinutes': day.sleepMinutes ?? 0,
  'sleepGoalMinutes': 480,
  'exerciseMinutes': day.exerciseMinutes,
  'exerciseGoalMinutes': 30,
  'habitScore': day.habitScore,
  'lastSyncedLabel': sourceLabel ?? '',
};

@pragma('vm:entry-point')
Future<void> wellnessWidgetBackgroundCallback(Uri? uri) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb || !Platform.isAndroid) return;
  final String userId =
      await SharedPreferencesAsync().getString(activeWellnessUserKey) ?? '';
  if (userId.isEmpty) return;
  final String action =
      uri?.host ??
      (uri?.pathSegments.isNotEmpty == true ? uri!.pathSegments.last : '');
  final ApiWellnessRepository repository = _localRepository(userId);
  if (action == 'sync') {
    await _syncHealthConnect(userId, pushWidgets: true);
    await WellnessWidgetService.markDirty();
    return;
  } else {
    await applyWellnessWidgetAction(action, repository);
    await WellnessWidgetService.markDirty();
  }
  final WellnessDay day = await repository.cachedToday();
  final String? source = await SharedPreferencesHealthConnectStore()
      .sourceLabel(userId);
  await WellnessWidgetService.refresh(day, sourceLabel: source);
}

Future<void> applyWellnessWidgetAction(
  String action,
  ApiWellnessRepository repository,
) async {
  switch (action) {
    case 'water250':
      await repository.addWater(250);
      break;
    case 'water500':
      await repository.addWater(500);
      break;
    case 'walk10':
      await repository.logExercise('Walk', minutes: 10);
      break;
  }
}

@pragma('vm:entry-point')
void wellnessWorkmanagerDispatcher() {
  Workmanager().executeTask((
    String task,
    Map<String, dynamic>? inputData,
  ) async {
    WidgetsFlutterBinding.ensureInitialized();
    if (kIsWeb || !Platform.isAndroid || task != healthConnectSyncTask)
      return true;
    final String userId =
        await SharedPreferencesAsync().getString(activeWellnessUserKey) ?? '';
    if (userId.isEmpty) return true;
    try {
      await _syncHealthConnect(userId, pushWidgets: true);
      return true;
    } on Object {
      return false;
    }
  });
}

Future<void> _syncHealthConnect(
  String userId, {
  required bool pushWidgets,
}) async {
  await Firebase.initializeApp();
  final User? user = FirebaseAuth.instance.currentUser;
  if (user == null || user.uid != userId) return;
  final String? token = await user.getIdToken();
  final ApiClient api = ApiClient(
    baseUrl: kApiBaseUrl,
    accessToken: () => token,
  );
  try {
    final HealthConnectRepository repository = HealthConnectRepository(
      userId: userId,
      bridge: HealthPackageBridge(),
      api: ApiImportedStepsApi(api),
    );
    if (await repository.hasBackgroundReadPermission()) {
      await repository.syncIfDue(force: true);
    }
    if (pushWidgets) {
      final ApiWellnessRepository wellness = ApiWellnessRepository(
        api,
        userId: userId,
      );
      final WellnessDay day = await wellness.today();
      final String? source = await SharedPreferencesHealthConnectStore()
          .sourceLabel(userId);
      await WellnessWidgetService.refresh(day, sourceLabel: source);
    }
  } finally {
    api.dispose();
  }
}

ApiWellnessRepository _localRepository(String userId) => ApiWellnessRepository(
  ApiClient(baseUrl: kApiBaseUrl),
  userId: userId,
  localStore: SharedPreferencesWellnessStore(),
  deferNetwork: true,
);
