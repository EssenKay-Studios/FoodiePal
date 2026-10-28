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

  String get macros => 'Protein ${protein.round()} g · Carbs ${carbs.round()} g · Fat ${fat.round()} g';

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

class Db {
  static Database? _db;

  static Future<Database> get _d async => _db ??= await openDatabase(
    join(await getDatabasesPath(), 'diary.db'),
    version: 1,
    onCreate: (db, _) => db.execute(
      'CREATE TABLE entries(id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT, meal TEXT, name TEXT, grams REAL, kcal REAL, protein REAL, carbs REAL, fat REAL)',
    ),
  );

  static Future<void> add(Entry e) async => (await _d).insert('entries', e.toMap());

  static Future<void> delete(int id) async => (await _d).delete('entries', where: 'id = ?', whereArgs: [id]);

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
  static final themeMode = ValueNotifier(ThemeMode.values.byName(p.getString('theme') ?? 'system'));
}
