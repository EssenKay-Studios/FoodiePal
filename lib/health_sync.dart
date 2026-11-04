import 'dart:io';

import 'package:health/health.dart';
import 'package:workmanager/workmanager.dart';

import 'db.dart';

// Entries only store a day and meal, so each gets a time slot within its meal.
const _slots = {'Breakfast': (8, MealType.BREAKFAST), 'Lunch': (13, MealType.LUNCH), 'Snacks': (17, MealType.SNACK), 'Dinner': (20, MealType.DINNER)};

@pragma('vm:entry-point')
void healthSyncDispatcher() => Workmanager().executeTask((_, _) => HealthSync._run());

/// Writes the diary to Health Connect (Android) or Apple Health (iOS), one changed day at a time.
/// Android syncs in a WorkManager task. iOS has no equivalent for this, so it syncs while the app is open or just as it is left.
class HealthSync {
  static const _task = 'health-sync';
  static const _types = [HealthDataType.NUTRITION];
  static const _access = [HealthDataAccess.WRITE];
  static final _health = Health();
  static bool _syncing = false;

  // Apple Health keeps each nutrient as its own sample next to the meal, and deleting a meal leaves those behind.
  static const _iosNutrients = [
    HealthDataType.DIETARY_ENERGY_CONSUMED,
    HealthDataType.DIETARY_PROTEIN_CONSUMED,
    HealthDataType.DIETARY_CARBS_CONSUMED,
    HealthDataType.DIETARY_FATS_CONSUMED,
    HealthDataType.DIETARY_FIBER,
  ];

  static bool get enabled => Prefs.p.getBool('healthSync') ?? false;

  /// Returns why sync couldn't be turned on, or null once it's on.
  static Future<String?> enable() async {
    if (Platform.isAndroid && !await _health.isHealthConnectAvailable()) {
      await _health.installHealthConnect();
      return 'Install Health Connect, then turn this on again';
    }
    if (!await _health.requestAuthorization(_types, permissions: _access)) {
      return Platform.isIOS ? 'Allow nutrition access to sync with Apple Health' : 'Allow nutrition access to sync with Health Connect';
    }
    await Db.markAllUnsynced();
    await Prefs.p.setBool('healthSync', true);
    await schedule();
    return null;
  }

  static Future<void> disable() async {
    await Prefs.p.setBool('healthSync', false);
    if (Platform.isAndroid) await Workmanager().cancelByUniqueName(_task);
  }

  /// Turns sync off if access was revoked or Health Connect was removed.
  static Future<void> verifyAccess() async {
    if (enabled && !await _granted()) await disable();
  }

  static Future<void> schedule() async {
    if (!enabled || (await Db.unsyncedDays()).isEmpty) return;
    if (Platform.isAndroid) {
      await Workmanager().registerOneOffTask(_task, _task, existingWorkPolicy: ExistingWorkPolicy.replace);
    } else if (!_syncing) {
      _syncing = true;
      try {
        await _run();
      } finally {
        _syncing = false;
      }
    }
  }

  static Future<bool> _granted() async {
    if (Platform.isAndroid && !await _health.isHealthConnectAvailable()) return false;
    return await _health.hasPermissions(_types, permissions: _access) == true;
  }

  // false asks WorkManager to retry later; unsynced days stay marked until written.
  static Future<bool> _run() async {
    if (!await _granted()) return true;
    for (final row in await Db.unsyncedDays()) {
      if (!await _writeDay(row['date'] as String)) return false;
      await Db.markSynced(row['id'] as int);
    }
    return true;
  }

  // Replacing the whole day covers added, edited and deleted entries.
  static Future<bool> _writeDay(String date) async {
    final d = DateTime.parse(date);
    final entries = await Db.day(date);
    final dayEnd = DateTime(d.year, d.month, d.day + 1);
    if (!await _health.delete(type: HealthDataType.NUTRITION, startTime: d, endTime: dayEnd)) return false;
    if (Platform.isIOS) {
      for (final type in _iosNutrients) {
        if (!await _health.delete(type: type, startTime: d, endTime: dayEnd)) return false;
      }
    }
    final now = DateTime.now();
    for (final (i, e) in entries.indexed) {
      final (hour, type) = _slots[e.meal] ?? _slots['Snacks']!;
      var end = DateTime(d.year, d.month, d.day, hour, i + 1);
      if (end.isAfter(now)) end = now;
      final written = await _health.writeMeal(
        mealType: type,
        startTime: end.subtract(const Duration(minutes: 1)),
        endTime: end,
        clientRecordId: 'entry-${e.id}',
        name: e.name,
        caloriesConsumed: e.kcal,
        protein: e.protein,
        carbohydrates: e.carbs,
        fatTotal: e.fat,
        fiber: e.fibre,
        recordingMethod: RecordingMethod.manual,
      );
      if (!written) return false;
    }
    return true;
  }
}
