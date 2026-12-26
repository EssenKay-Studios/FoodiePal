import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'db.dart';
import 'health_sync.dart';
import 'log_meal.dart';
import 'meals.dart';
import 'settings.dart';
import 'stats.dart';
import 'today.dart';
import 'ui.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Prefs.p = await SharedPreferences.getInstance();
  await Db.loadFavoriteNames();
  if (Platform.isAndroid) await Workmanager().initialize(healthSyncDispatcher);
  HealthSync.schedule();
  runApp(const App());
}

class App extends StatefulWidget {
  const App({super.key});

  /// Set while another screen like the camera or a file picker is open, so coming back from it keeps the user's place.
  static bool keepPlace = false;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  int session = 0;
  bool away = false;

  /// [App.keepPlace] as it stood when the app went to the background, so it covers that one trip only.
  bool keepThisTrip = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Every return from the background starts over: logo, then Home on today.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      away = true;
      // Only the trip that follows a picker or permission screen keeps its place; a flag left over from one that never left the app must not.
      keepThisTrip = App.keepPlace;
      App.keepPlace = false;
      HealthSync.schedule();
    }
    if (state == AppLifecycleState.resumed) HealthSync.schedule();
    if (state == AppLifecycleState.resumed && away) {
      away = false;
      if (keepThisTrip) {
        keepThisTrip = false;
        return;
      }
      selectedDay.value = dateOnly(DateTime.now());
      setState(() => session++);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: Prefs.themeMode,
    builder: (_, mode, _) => MaterialApp(
      key: ValueKey(session),
      title: 'FoodiePal',
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      themeMode: mode,
      home: const Splash(),
    ),
  );
}

/// Fills the logo in as a loader while the food database loads, then fades into the app.
class Splash extends StatefulWidget {
  const Splash({super.key});

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final logo = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  bool loaded = false, ready = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    // However the app was opened, it opens on today.
    selectedDay.value = dateOnly(DateTime.now());
    final load = loadFoods().then((_) => loaded = true);
    await logo.forward();
    if (!mounted) return;
    // Still loading: keep the amber curve sweeping until the data is in.
    if (!loaded) {
      logo.repeat(min: 0.6, period: const Duration(milliseconds: 1500));
      await load;
      if (!mounted) return;
      logo.value = 1;
      logo.stop();
    }
    await Future.delayed(const Duration(milliseconds: 200));
    if (mounted) setState(() => ready = true);
  }

  @override
  void dispose() {
    logo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 300),
    child: ready
        ? const Home()
        : Scaffold(
            key: const ValueKey('splash'),
            body: Center(
              child: AnimatedBuilder(
                animation: logo,
                builder: (context, _) =>
                    CustomPaint(size: const Size.square(132), painter: LogoPainter(MediaQuery.disableAnimationsOf(context) ? 1 : logo.value)),
              ),
            ),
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

  Widget _title() => tab == 1
      ? ValueListenableBuilder(valueListenable: selectedDay, builder: (_, day, _) => Text(dayKey(day) == dayKey(DateTime.now()) ? "Today's Meals" : 'Meals'))
      : Text(tab == 2 ? 'Insights' : 'Profile & Goals');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: tab == 0 ? null : AppBar(title: _title()),
    body: SafeArea(
      bottom: false,
      child: switch (tab) {
        0 => TodayScreen(onOpenLog: () => _go(1)),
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
