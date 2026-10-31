import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

String dayKey(DateTime d) => d.toIso8601String().substring(0, 10);

class Entry {
  final int? id;
  final String date, meal, name;
  final double grams, kcal, protein, carbs, fat;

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
  );

  Map<String, Object?> toMap() => {'date': date, 'meal': meal, 'name': name, 'grams': grams, 'kcal': kcal, 'protein': protein, 'carbs': carbs, 'fat': fat};

  List<String> get macros => ['Protein ${protein.round()} g', 'Carbs ${carbs.round()} g', 'Fat ${fat.round()} g'];

  Entry scaled(double g) {
    final r = grams == 0 ? 0 : g / grams;
    return Entry(date: date, meal: meal, name: name, grams: g, kcal: kcal * r, protein: protein * r, carbs: carbs * r, fat: fat * r);
  }

  static Entry total(String date, List<Entry> list) => list.fold(
    Entry(date: date, name: 'Total', grams: 0, kcal: 0, protein: 0, carbs: 0, fat: 0),
    (a, e) => Entry(
      date: date,
      name: 'Total',
      grams: a.grams + e.grams,
      kcal: a.kcal + e.kcal,
      protein: a.protein + e.protein,
      carbs: a.carbs + e.carbs,
      fat: a.fat + e.fat,
    ),
  );
}

const meals = ['Breakfast', 'Lunch', 'Dinner', 'Snacks'];

String mealForNow() {
  final h = DateTime.now().hour;
  return h < 11 ? 'Breakfast' : (h < 16 ? 'Lunch' : (h < 19 ? 'Snacks' : 'Dinner'));
}

/// The day shown across Home and Log.
final selectedDay = ValueNotifier(DateTime.now());

/// Reloads a screen whenever the diary or the selected day changes.
mixin DiaryData<T extends StatefulWidget> on State<T> {
  late final _source = Listenable.merge([Db.changes, selectedDay]);

  void reload();

  @override
  void initState() {
    super.initState();
    _source.addListener(reload);
    reload();
  }

  @override
  void dispose() {
    _source.removeListener(reload);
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
  static const _createSaved = 'CREATE TABLE saved_foods(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, items TEXT)';

  static Future<Database> get _d async => _db ??= await openDatabase(
    join(await getDatabasesPath(), 'diary.db'),
    version: 2,
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE entries(id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT, meal TEXT, name TEXT, grams REAL, kcal REAL, protein REAL, carbs REAL, fat REAL)',
      );
      await db.execute(_createSaved);
    },
    onUpgrade: (db, from, _) async {
      if (from < 2) await db.execute(_createSaved);
    },
  );

  static Future<void> addSavedFood(String name, List<Entry> items) async =>
      (await _d).insert('saved_foods', {'name': name, 'items': jsonEncode(items.map((e) => e.toMap()).toList())});

  static Future<List<Entry>> recent() async => (await (await _d).rawQuery(
    "SELECT '' date, name, grams, kcal, protein, carbs, fat FROM entries GROUP BY lower(name) ORDER BY MAX(id) DESC LIMIT 30",
  )).map(Entry.fromMap).toList();

  static Future<void> deleteSavedFood(int id) async => (await _d).delete('saved_foods', where: 'id = ?', whereArgs: [id]);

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

  static Future<List<Entry>> day(String date) async =>
      (await (await _d).query('entries', where: 'date = ?', whereArgs: [date], orderBy: 'id')).map(Entry.fromMap).toList();

  static Future<List<Entry>> dailyTotals(String from, String to) async => (await (await _d).rawQuery(
    'SELECT date, SUM(kcal) kcal, SUM(protein) protein, SUM(carbs) carbs, SUM(fat) fat FROM entries WHERE date BETWEEN ? AND ? GROUP BY date',
    [from, to],
  )).map(Entry.fromMap).toList();
}

class Prefs {
  static late SharedPreferences p;
  static String get apiKey => p.getString('apiKey') ?? '';
  static double get kcalGoal => p.getDouble('kcalGoal') ?? 2000;
  static double get proteinGoal => p.getDouble('proteinGoal') ?? 100;
  // Split from the calorie goal: 25% of energy from fat, the rest after protein from carbs.
  static double get fatGoal => kcalGoal * 0.25 / 9;
  static double get carbGoal => ((kcalGoal * 0.75 - proteinGoal * 4) / 4).clamp(0, double.infinity);
  static final themeMode = ValueNotifier(ThemeMode.values.byName(p.getString('theme') ?? 'system'));
}
