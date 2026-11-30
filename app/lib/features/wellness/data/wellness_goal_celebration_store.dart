/// Local once-per-day record for Wellness goal-reached feedback.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract interface class WellnessGoalCelebrationStore {
  Future<Set<String>> markNewlyReached({
    required String userId,
    required String day,
    required Set<String> reached,
  });
}

class SharedPreferencesWellnessGoalCelebrationStore
    implements WellnessGoalCelebrationStore {
  SharedPreferencesWellnessGoalCelebrationStore([
    SharedPreferencesAsync? preferences,
  ]) : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  String _key(String userId, String day) =>
      'wellness.v1.$userId.celebrated.$day';

  @override
  Future<Set<String>> markNewlyReached({
    required String userId,
    required String day,
    required Set<String> reached,
  }) async {
    if (reached.isEmpty) return <String>{};
    final String key = _key(userId, day);
    final Set<String> already =
        (await _preferences.getStringList(key) ?? <String>[]).toSet();
    final Set<String> newlyReached = reached.difference(already);
    if (newlyReached.isNotEmpty) {
      await _preferences.setStringList(
        key,
        <String>{...already, ...newlyReached}.toList()..sort(),
      );
    }
    return newlyReached;
  }
}

final wellnessGoalCelebrationStoreProvider =
    Provider<WellnessGoalCelebrationStore>(
      (ref) => SharedPreferencesWellnessGoalCelebrationStore(),
    );
