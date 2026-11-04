import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

String dayKey(DateTime d) => d.toIso8601String().substring(0, 10);

class Entry {
  final int? id;
  final String date, meal, name;
  final double grams, kcal, protein, carbs, fat, fibre;

  /// Set on foods logged together as a meal: that logging's id, and the meal's name.
  final String? group, groupName;

  Entry({
    this.id,
    required this.date,
    this.meal = '',
    required this.name,
    required this.grams,
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.fibre = 0,
    this.group,
    this.groupName,
  });

  factory Entry.fromMap(Map<String, Object?> m) => Entry(
    id: m['id'] as int?,
    date: m['date'] as String,
    meal: m['meal'] as String? ?? '',
    name: m['name'] as String? ?? '',
    grams: (m['grams'] as num? ?? 0).toDouble(),
    kcal: (m['kcal'] as num).toDouble(),
    protein: (m['protein'] as num).toDouble(),
    carbs: (m['carbs'] as num).toDouble(),
    fat: (m['fat'] as num).toDouble(),
    fibre: (m['fibre'] as num? ?? 0).toDouble(),
    group: m['grp'] as String?,
    groupName: m['grp_name'] as String?,
  );

  Map<String, Object?> toMap() => {
    'date': date,
    'meal': meal,
    'name': name,
    'grams': grams,
    'kcal': kcal,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'fibre': fibre,
    'grp': group,
    'grp_name': groupName,
  };

  /// This item as a per-100 g food, the shape favorites and search results use.
  Map<String, dynamic> get asFood => {
    'n': name,
    'k': kcal * 100 / grams,
    'p': protein * 100 / grams,
    'c': carbs * 100 / grams,
    'f': fat * 100 / grams,
    'fi': fibre * 100 / grams,
    's': {'your portion': grams},
  };

  List<String> get macros => ['Protein ${protein.round()} g', 'Carbs ${carbs.round()} g', 'Fat ${fat.round()} g', 'Fibre ${fibreText(fibre)} g'];

  Entry scaledBy(double r) => Entry(
    date: date,
    meal: meal,
    name: name,
    grams: grams * r,
    kcal: kcal * r,
    protein: protein * r,
    carbs: carbs * r,
    fat: fat * r,
    fibre: fibre * r,
    group: group,
    groupName: groupName,
  );

  Entry scaled(double g) {
    final r = grams == 0 ? 0 : g / grams;
    return Entry(
      date: date,
      meal: meal,
      name: name,
      grams: g,
      kcal: kcal * r,
      protein: protein * r,
      carbs: carbs * r,
      fat: fat * r,
      fibre: fibre * r,
      group: group,
      groupName: groupName,
    );
  }

  static Entry total(String date, List<Entry> list) => list.fold(
    Entry(date: date, name: 'Total', grams: 0, kcal: 0, protein: 0, carbs: 0, fat: 0, fibre: 0),
    (a, e) => Entry(
      date: date,
      name: 'Total',
      grams: a.grams + e.grams,
      kcal: a.kcal + e.kcal,
      protein: a.protein + e.protein,
      carbs: a.carbs + e.carbs,
      fat: a.fat + e.fat,
      fibre: a.fibre + e.fibre,
    ),
  );
}

/// Fibre comes in small amounts, so it keeps a decimal below 10 g.
String fibreText(double g) => g >= 10 ? '${g.round()}' : g.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

const meals = ['Breakfast', 'Lunch', 'Snacks', 'Dinner'];

String mealForNow() {
  final h = DateTime.now().hour;
  return h < 11 ? 'Breakfast' : (h < 16 ? 'Lunch' : (h < 19 ? 'Snacks' : 'Dinner'));
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// The day shown across Home and Log.
final selectedDay = ValueNotifier(dateOnly(DateTime.now()));

/// Reloads a screen whenever the diary changes.
mixin DiaryData<T extends StatefulWidget> on State<T> {
  void reload();

  @override
  void initState() {
    super.initState();
    Db.changes.addListener(reload);
    reload();
  }

  @override
  void dispose() {
    Db.changes.removeListener(reload);
    super.dispose();
  }
}

class SavedFood {
  final int? id;
  final String name;
  final List<Entry> items;
  SavedFood({this.id, required this.name, required this.items});
}

class Db {
  static Database? _db;
  static final changes = ValueNotifier(0);
  static final favoriteNames = ValueNotifier(<String>{});
  static const _createFavorites = 'CREATE TABLE favorites(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT UNIQUE COLLATE NOCASE, food TEXT)';
  static const _createSaved = 'CREATE TABLE saved_foods(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, items TEXT)';
  // Days awaiting Health Connect sync. A new change replaces the row, giving it a new id.
  static const _createUnsynced = [
    'CREATE TABLE health_unsynced(id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT UNIQUE)',
    'CREATE TRIGGER entries_added AFTER INSERT ON entries BEGIN INSERT OR REPLACE INTO health_unsynced(date) VALUES (NEW.date); END',
    'CREATE TRIGGER entries_updated AFTER UPDATE ON entries BEGIN INSERT OR REPLACE INTO health_unsynced(date) VALUES (OLD.date), (NEW.date); END',
    'CREATE TRIGGER entries_deleted AFTER DELETE ON entries BEGIN INSERT OR REPLACE INTO health_unsynced(date) VALUES (OLD.date); END',
  ];
  static const _backupTables = ['entries', 'saved_foods', 'favorites'];

  static Future<Database> get _d async => _db ??= await openDatabase(
    join(await getDatabasesPath(), 'diary.db'),
    version: 6,
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE entries(id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT, meal TEXT, name TEXT, grams REAL, kcal REAL, protein REAL, carbs REAL, fat REAL, grp TEXT, grp_name TEXT, fibre REAL NOT NULL DEFAULT 0)',
      );
      await db.execute(_createSaved);
      await db.execute(_createFavorites);
      for (final sql in _createUnsynced) {
        await db.execute(sql);
      }
    },
    onUpgrade: (db, from, _) async {
      if (from < 2) await db.execute(_createSaved);
      if (from < 3) await db.execute(_createFavorites);
      if (from < 4) {
        for (final sql in _createUnsynced) {
          await db.execute(sql);
        }
      }
      if (from < 5) {
        await db.execute('ALTER TABLE entries ADD COLUMN grp TEXT');
        await db.execute('ALTER TABLE entries ADD COLUMN grp_name TEXT');
        // My Foods is gone: its single foods become favorites.
        for (final row in await db.query('saved_foods')) {
          final items = jsonDecode(row['items'] as String) as List;
          if (items.length != 1) continue;
          final e = Entry.fromMap(Map<String, Object?>.from(items.single));
          if (e.grams <= 0) continue;
          await db.insert('favorites', _favoriteRow(e.asFood), conflictAlgorithm: ConflictAlgorithm.ignore);
          await db.delete('saved_foods', where: 'id = ?', whereArgs: [row['id']]);
        }
      }
      if (from < 6) await db.execute('ALTER TABLE entries ADD COLUMN fibre REAL NOT NULL DEFAULT 0');
    },
  );

  static Map<String, Object?> _favoriteRow(Map<String, dynamic> food) => {
    'name': food['n'],
    'food': jsonEncode({
      for (final k in ['n', 'k', 'p', 'c', 'f', 'fi', 's']) k: food[k],
    }),
  };

  static Future<void> loadFavoriteNames() async => favoriteNames.value = {
    for (final m in await (await _d).query('favorites', columns: ['name'])) (m['name'] as String).toLowerCase(),
  };

  // A saved meal is a template, so its items aren't tied to any logged meal.
  static String _itemsJson(List<Entry> items) => jsonEncode(items.map((e) => {...e.toMap(), 'grp': null, 'grp_name': null}).toList());

  static Future<List<Map<String, Object?>>> unsyncedDays() async => (await _d).query('health_unsynced', orderBy: 'date DESC');

  static Future<void> markSynced(int id) async => (await _d).delete('health_unsynced', where: 'id = ?', whereArgs: [id]);

  static Future<void> markAllUnsynced() async => (await _d).execute('INSERT OR IGNORE INTO health_unsynced(date) SELECT DISTINCT date FROM entries');

  static Future<String> exportJson() async {
    final db = await _d;
    return jsonEncode({
      'app': 'foodiepal',
      'version': 1,
      for (final t in _backupTables) t: await db.query(t),
      'settings': {
        for (final k in [...Prefs.textKeys, ...Prefs.goalKeys]) k: Prefs.p.get(k),
      },
    });
  }

  /// Replaces all diary data and settings; a file that can't be read changes nothing.
  static Future<void> importJson(String json) async {
    final data = jsonDecode(json) as Map<String, dynamic>;
    if (data['app'] != 'foodiepal') throw const FormatException('Not a FoodiePal backup');
    final settings = data['settings'] as Map<String, dynamic>;
    final theme = ThemeMode.values.byName(settings['theme'] as String? ?? 'system');
    await (await _d).transaction((txn) async {
      final batch = txn.batch();
      for (final t in _backupTables) {
        batch.delete(t);
        for (final row in data[t] as List) {
          batch.insert(t, Map<String, Object?>.from(row));
        }
      }
      await batch.commit(noResult: true);
    });
    await loadFavoriteNames();
    await Prefs.restore(settings);
    Prefs.themeMode.value = theme;
    changes.value++;
  }

  static Future<List<Map<String, dynamic>>> favorites() async =>
      (await (await _d).query('favorites', orderBy: 'id DESC')).map((m) => jsonDecode(m['food'] as String) as Map<String, dynamic>).toList();

  static Future<void> addFavorite(Map<String, dynamic> food) async {
    await (await _d).insert('favorites', _favoriteRow(food), conflictAlgorithm: ConflictAlgorithm.ignore);
    await loadFavoriteNames();
    changes.value++;
  }

  static Future<void> removeFavorite(String name) async {
    await (await _d).delete('favorites', where: 'name = ?', whereArgs: [name]);
    await loadFavoriteNames();
    changes.value++;
  }

  static Future<void> addSavedFood(String name, List<Entry> items) async {
    await (await _d).insert('saved_foods', {'name': name, 'items': _itemsJson(items)});
    changes.value++;
  }

  static Future<void> updateSavedFood(int id, String name, List<Entry> items) async {
    await (await _d).update('saved_foods', {'name': name, 'items': _itemsJson(items)}, where: 'id = ?', whereArgs: [id]);
    changes.value++;
  }

  static Future<List<Entry>> recent() async => (await (await _d).rawQuery(
    "SELECT '' date, name, grams, kcal, protein, carbs, fat, fibre FROM entries GROUP BY lower(name) ORDER BY MAX(id) DESC LIMIT 30",
  )).map(Entry.fromMap).toList();

  static Future<void> deleteSavedFood(int id) async {
    await (await _d).delete('saved_foods', where: 'id = ?', whereArgs: [id]);
    changes.value++;
  }

  static Future<List<SavedFood>> savedFoods() async => (await (await _d).query('saved_foods', orderBy: 'name COLLATE NOCASE'))
      .map(
        (m) => SavedFood(
          id: m['id'] as int,
          name: m['name'] as String,
          items: (jsonDecode(m['items'] as String) as List).map((i) => Entry.fromMap(Map<String, Object?>.from(i))).toList(),
        ),
      )
      .toList();

  static Future<void> add(Entry e) async {
    await (await _d).insert('entries', e.toMap());
    Db.changes.value++;
  }

  static Future<void> update(int id, Entry e) async {
    await (await _d).update('entries', e.toMap(), where: 'id = ?', whereArgs: [id]);
    Db.changes.value++;
  }

  static Future<void> delete(int id) async {
    await (await _d).delete('entries', where: 'id = ?', whereArgs: [id]);
    Db.changes.value++;
  }

  static Future<List<Entry>> group(String group) async =>
      (await (await _d).query('entries', where: 'grp = ?', whereArgs: [group], orderBy: 'id')).map(Entry.fromMap).toList();

  static Future<void> moveGroup(String group, String meal) async {
    await (await _d).update('entries', {'meal': meal}, where: 'grp = ?', whereArgs: [group]);
    Db.changes.value++;
  }

  static Future<void> deleteGroup(String group) async {
    await (await _d).delete('entries', where: 'grp = ?', whereArgs: [group]);
    Db.changes.value++;
  }

  static Future<List<Entry>> day(String date) async =>
      (await (await _d).query('entries', where: 'date = ?', whereArgs: [date], orderBy: 'id')).map(Entry.fromMap).toList();

  static Future<Map<String, Set<String>>> loggedMeals(String from, String to) async {
    final out = <String, Set<String>>{};
    final rows = await (await _d).rawQuery('SELECT DISTINCT date, meal FROM entries WHERE date BETWEEN ? AND ?', [from, to]);
    for (final r in rows) {
      out.putIfAbsent(r['date'] as String, () => {}).add(r['meal'] as String? ?? '');
    }
    return out;
  }

  /// Calories per meal for each day in the range.
  static Future<Map<String, Map<String, double>>> mealCalories(String from, String to) async {
    final out = <String, Map<String, double>>{};
    final rows = await (await _d).rawQuery('SELECT date, meal, SUM(kcal) kcal FROM entries WHERE date BETWEEN ? AND ? GROUP BY date, meal', [from, to]);
    for (final r in rows) {
      final meal = meals.contains(r['meal']) ? r['meal'] as String : 'Snacks';
      final day = out.putIfAbsent(r['date'] as String, () => {});
      day[meal] = (day[meal] ?? 0) + (r['kcal'] as num).toDouble();
    }
    return out;
  }

  static Future<List<Entry>> dailyTotals(String from, String to) async => (await (await _d).rawQuery(
    'SELECT date, SUM(kcal) kcal, SUM(protein) protein, SUM(carbs) carbs, SUM(fat) fat, SUM(fibre) fibre FROM entries WHERE date BETWEEN ? AND ? GROUP BY date',
    [from, to],
  )).map(Entry.fromMap).toList();
}

enum AiProvider {
  claude('Claude', 'apiKey', 'sk-ant-...', 'console.anthropic.com', true),
  gemini('Gemini', 'geminiKey', 'AIza...', 'aistudio.google.com/apikey', true),
  deepseek('DeepSeek', 'deepseekKey', 'sk-...', 'platform.deepseek.com', false);

  final String label, prefKey, hint, site;

  /// Whether it can read a photo of a meal.
  final bool vision;
  const AiProvider(this.label, this.prefKey, this.hint, this.site, this.vision);
}

class Prefs {
  static late SharedPreferences p;
  // What a backup holds. The API key is a secret, so it stays on the device.
  static const textKeys = ['name', 'height', 'weight', 'age', 'sex', 'activity', 'goal', 'theme', 'aiProvider'];
  static const goalKeys = ['kcalGoal', 'proteinGoal', 'fibreGoal'];

  static Future<void> restore(Map<String, dynamic> settings) async {
    for (final k in textKeys) {
      final v = settings[k];
      await (v is String ? p.setString(k, v) : p.remove(k));
    }
    for (final k in goalKeys) {
      final v = settings[k];
      await (v is num ? p.setDouble(k, v.toDouble()) : p.remove(k));
    }
  }

  /// Which AI service reads photos and writes insights.
  static AiProvider get provider => AiProvider.values.firstWhere((a) => a.name == p.getString('aiProvider'), orElse: () => AiProvider.claude);
  static String get apiKey => p.getString(provider.prefKey) ?? '';
  static double get kcalGoal => p.getDouble('kcalGoal') ?? 2000;
  static double get proteinGoal => p.getDouble('proteinGoal') ?? 100;
  // Split from the calorie goal: 25% of energy from fat, the rest after protein from carbs.
  static double get fatGoal => kcalGoal * 0.25 / 9;
  // The usual guidance is about 14 g of fibre per 1,000 kcal, unless a goal is set.
  static double get fibreGoal => p.getDouble('fibreGoal') ?? (kcalGoal * 14 / 1000).roundToDouble();
  static double get carbGoal => ((kcalGoal * 0.75 - proteinGoal * 4) / 4).clamp(0, double.infinity);
  static final themeMode = ValueNotifier(ThemeMode.values.byName(p.getString('theme') ?? 'system'));
}
