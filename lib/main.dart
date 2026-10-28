import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db.dart';
import 'settings.dart';
import 'stats.dart';
import 'today.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Prefs.p = await SharedPreferences.getInstance();
  runApp(const App());
}

ThemeData _theme(Brightness b) {
  final light = b == Brightness.light;
  final cs = ColorScheme.fromSeed(seedColor: const Color(0xFF0072E5), brightness: b, dynamicSchemeVariant: DynamicSchemeVariant.fidelity);
  return ThemeData(
    colorScheme: cs,
    scaffoldBackgroundColor: light ? const Color(0xFFF2F4F7) : cs.surface,
    appBarTheme: AppBarTheme(backgroundColor: cs.primary, foregroundColor: cs.onPrimary, centerTitle: true),
    cardTheme: CardThemeData(
      elevation: 0,
      color: light ? Colors.white : cs.surfaceContainer,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: light ? Colors.white : cs.surfaceContainer, indicatorColor: cs.primaryContainer),
  );
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: Prefs.themeMode,
    builder: (_, mode, _) => MaterialApp(
      title: 'FoodiePal',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: mode,
      home: const Home(),
    ),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(['Diary', 'Progress', 'Goals'][tab])),
    body: [const TodayScreen(), const StatsScreen(), const SettingsScreen()][tab],
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (i) => setState(() => tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Diary'),
        NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: 'Progress'),
        NavigationDestination(icon: Icon(Icons.flag_outlined), selectedIcon: Icon(Icons.flag), label: 'Goals'),
      ],
    ),
  );
}
