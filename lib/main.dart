import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db.dart';
import 'log_meal.dart';
import 'meals.dart';
import 'settings.dart';
import 'stats.dart';
import 'today.dart';
import 'ui.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Prefs.p = await SharedPreferences.getInstance();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: Prefs.themeMode,
    builder: (_, mode, _) => MaterialApp(
      title: 'FoodiePal',
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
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

  void _go(int i) => setState(() => tab = i);

  Widget _item(int i, IconData icon, IconData active, String label) {
    final color = tab == i ? context.c.green : context.c.muted;
    return Expanded(
      child: InkWell(
        onTap: () => _go(i),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(tab == i ? active : icon, color: color, size: 24),
              const SizedBox(height: 4),
              Text(
                label,
                style: context.type.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['', "Today's Meals", 'Insights', 'Profile & Goals'];
    return Scaffold(
      appBar: tab == 0 ? null : AppBar(title: Text(titles[tab])),
      body: SafeArea(
        bottom: false,
        child: switch (tab) {
          0 => TodayScreen(onOpenLog: () => _go(1), onOpenInsights: () => _go(2)),
          1 => const MealsScreen(),
          2 => const StatsScreen(),
          _ => const SettingsScreen(),
        },
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: context.c.card,
          border: Border(top: BorderSide(color: context.c.border)),
        ),
        child: SafeArea(
          child: Row(
            children: [
              _item(0, Icons.home_outlined, Icons.home, 'Home'),
              _item(1, Icons.menu_book_outlined, Icons.menu_book, 'Log'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Tooltip(
                  message: 'Log a meal',
                  child: Material(
                    color: context.c.green,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LogMealScreen(meal: mealForNow()))),
                      child: const SizedBox.square(dimension: 54, child: Icon(Icons.add, color: Colors.white, size: 28)),
                    ),
                  ),
                ),
              ),
              _item(2, Icons.bar_chart_outlined, Icons.bar_chart, 'Insights'),
              _item(3, Icons.person_outline, Icons.person, 'Profile'),
            ],
          ),
        ),
      ),
    );
  }
}
