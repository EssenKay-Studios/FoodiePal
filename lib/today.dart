import 'package:flutter/material.dart';

import 'claude.dart';
import 'db.dart';
import 'log_meal.dart';
import 'ui.dart';

const mealIcons = {
  'Breakfast': Icons.free_breakfast_outlined,
  'Lunch': Icons.lunch_dining_outlined,
  'Dinner': Icons.dinner_dining_outlined,
  'Snacks': Icons.cookie_outlined,
};

/// Swipes between days, kept in step with [selectedDay]. Swipe right for earlier days; today is the last page.
class DayPager extends StatefulWidget {
  final Widget Function(DateTime day) builder;
  const DayPager({super.key, required this.builder});

  @override
  State<DayPager> createState() => _DayPagerState();
}

class _DayPagerState extends State<DayPager> {
  final today = dateOnly(DateTime.now());
  late final controller = PageController(initialPage: _page(selectedDay.value));

  int _page(DateTime d) => DateTime.utc(today.year, today.month, today.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  DateTime _day(int page) => DateTime(today.year, today.month, today.day - page);

  void _follow() {
    if (!controller.hasClients) return;
    final target = _page(selectedDay.value), current = controller.page?.round() ?? target;
    if (current == target) return;
    if ((current - target).abs() == 1) {
      controller.animateToPage(target, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    } else {
      controller.jumpToPage(target);
    }
  }

  @override
  void initState() {
    super.initState();
    selectedDay.addListener(_follow);
  }

  @override
  void dispose() {
    selectedDay.removeListener(_follow);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: controller,
    reverse: true,
    onPageChanged: (i) => selectedDay.value = _day(i),
    itemBuilder: (_, i) => widget.builder(_day(i)),
  );
}

/// Arrows either side of the date, so it's clear days can be stepped and swiped.
class DayNav extends StatelessWidget {
  const DayNav({super.key});

  void _shift(int days) {
    final d = selectedDay.value;
    selectedDay.value = DateTime(d.year, d.month, d.day + days);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: selectedDay,
    builder: (_, day, _) => Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SquareButton(Icons.chevron_left, tooltip: 'Previous day', onTap: () => _shift(-1)),
        const DayPill(),
        SquareButton(Icons.chevron_right, tooltip: 'Next day', onTap: dayKey(day) == dayKey(DateTime.now()) ? null : () => _shift(1)),
      ],
    ),
  );
}

/// Selected-day pill that opens the calendar.
class DayPill extends StatelessWidget {
  const DayPill({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: selectedDay,
    builder: (context, day, _) => Material(
      color: context.c.card,
      shape: StadiumBorder(side: BorderSide(color: context.c.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showModalBottomSheet(context: context, showDragHandle: true, isScrollControlled: true, builder: (_) => const CalendarSheet()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.calendar_today_outlined, size: 14),
              const SizedBox(width: 6),
              Text(shortDate(day), style: context.type.labelLarge),
              const Icon(Icons.keyboard_arrow_down, size: 18),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Month calendar whose days show a coloured dot for each meal logged. Swipe for other months.
class CalendarSheet extends StatefulWidget {
  const CalendarSheet({super.key});

  @override
  State<CalendarSheet> createState() => _CalendarSheetState();
}

class _CalendarSheetState extends State<CalendarSheet> {
  final now = dateOnly(DateTime.now());
  late final int startPage = (now.year - selectedDay.value.year) * 12 + now.month - selectedDay.value.month;
  late final controller = PageController(initialPage: startPage);
  late int page = startPage;

  DateTime _month(int p) => DateTime(now.year, now.month - p);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _month(page);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                SquareButton(
                  Icons.chevron_left,
                  tooltip: 'Previous month',
                  onTap: () => controller.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                ),
                Expanded(
                  child: Text('${longMonths[m.month - 1]} ${m.year}', textAlign: TextAlign.center, style: context.type.titleLarge),
                ),
                SquareButton(
                  Icons.chevron_right,
                  tooltip: 'Next month',
                  onTap: page == 0 ? null : () => controller.previousPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final d in 'MTWTFSS'.split(''))
                  Expanded(
                    child: Text(d, textAlign: TextAlign.center, style: context.type.bodySmall),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 320,
              child: PageView.builder(
                controller: controller,
                reverse: true,
                onPageChanged: (p) => setState(() => page = p),
                itemBuilder: (_, p) => _MonthGrid(month: _month(p), today: now, key: ValueKey(p)),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: [
                for (final meal in meals)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Dot(context.c.meal(meal), 8),
                      const SizedBox(width: 5),
                      Text(meal, style: context.type.bodySmall),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  final double size;
  const _Dot(this.color, this.size);

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _MonthGrid extends StatefulWidget {
  final DateTime month, today;
  const _MonthGrid({super.key, required this.month, required this.today});

  @override
  State<_MonthGrid> createState() => _MonthGridState();
}

class _MonthGridState extends State<_MonthGrid> {
  Map<String, Set<String>> logged = {};

  @override
  void initState() {
    super.initState();
    final m = widget.month;
    Db.loggedMeals(dayKey(m), dayKey(DateTime(m.year, m.month + 1, 0))).then((l) {
      if (mounted) setState(() => logged = l);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = widget.month;
    final count = DateTime(m.year, m.month + 1, 0).day;
    final blank = m.weekday - 1;
    return GridView.count(
      crossAxisCount: 7,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 0.92,
      children: [
        for (var i = 0; i < blank; i++) const SizedBox(),
        for (var i = 1; i <= count; i++)
          Builder(
            builder: (context) {
              final d = DateTime(m.year, m.month, i);
              final selected = dayKey(d) == dayKey(selectedDay.value);
              final future = d.isAfter(widget.today);
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: future
                    ? null
                    : () {
                        selectedDay.value = d;
                        Navigator.pop(context);
                      },
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: selected ? c.green : null, shape: BoxShape.circle),
                      child: Text(
                        '$i',
                        style: context.type.labelLarge?.copyWith(
                          color: selected ? Colors.white : (future ? c.border : c.ink),
                          fontWeight: dayKey(d) == dayKey(widget.today) ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 6,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final meal in meals)
                            if (logged[dayKey(d)]?.contains(meal) ?? false)
                              Padding(padding: const EdgeInsets.symmetric(horizontal: 1), child: _Dot(c.meal(meal), 5)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

class TodayScreen extends StatelessWidget {
  final VoidCallback onOpenLog;
  const TodayScreen({super.key, required this.onOpenLog});

  @override
  Widget build(BuildContext context) {
    final name = Prefs.p.getString('name')?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name.isEmpty ? 'Hey there!' : 'Hey $name!', style: context.type.headlineSmall),
              const SizedBox(height: 12),
              const DayNav(),
            ],
          ),
        ),
        Expanded(
          child: DayPager(
            builder: (day) => _DayHome(key: ValueKey(dayKey(day)), day: day, onOpenLog: onOpenLog),
          ),
        ),
      ],
    );
  }
}

class _DayHome extends StatefulWidget {
  final DateTime day;
  final VoidCallback onOpenLog;
  const _DayHome({super.key, required this.day, required this.onOpenLog});

  @override
  State<_DayHome> createState() => _DayHomeState();
}

class _DayHomeState extends State<_DayHome> with DiaryData {
  List<Entry> entries = [];
  Map<String, Entry> week = {};
  String? verdict;
  bool loadingVerdict = false;

  String get date => dayKey(widget.day);
  late final monday = DateTime(widget.day.year, widget.day.month, widget.day.day - widget.day.weekday + 1);
  late final days = List.generate(7, (i) => DateTime(monday.year, monday.month, monday.day + i));

  @override
  Future<void> reload() async {
    final e = await Db.day(date);
    final w = await Db.dailyTotals(dayKey(days.first), dayKey(days.last));
    if (!mounted) return;
    setState(() {
      entries = e;
      week = {for (final x in w) x.date: x};
      verdict = null;
    });
  }

  Future<void> _getVerdict() async {
    if (!await ensureClaudeKey(context)) return;
    setState(() => loadingVerdict = true);
    try {
      final v = await dayVerdict(entries, date == dayKey(DateTime.now()));
      if (mounted) setState(() => verdict = v);
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
    if (mounted) setState(() => loadingVerdict = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final t = Entry.total(date, entries);
    final over = t.kcal > Prefs.kcalGoal;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Center(
          child: SizedBox.square(
            dimension: 190,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: (t.kcal / Prefs.kcalGoal).clamp(0, 1),
                  strokeWidth: 13,
                  strokeCap: StrokeCap.round,
                  color: over ? c.over : c.green,
                  backgroundColor: c.track,
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.local_fire_department, color: c.flame, size: 24),
                    Text(commas(t.kcal), style: context.type.displaySmall?.copyWith(fontSize: 34)),
                    const SizedBox(height: 2),
                    Text('of ${commas(Prefs.kcalGoal)} kcal', style: context.type.labelMedium),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            _macro('Carbs', t.carbs, Prefs.carbGoal, c.carbs),
            const SizedBox(width: 16),
            _macro('Protein', t.protein, Prefs.proteinGoal, c.protein),
            const SizedBox(width: 16),
            _macro('Fat', t.fat, Prefs.fatGoal, c.fat),
            const SizedBox(width: 16),
            _macro('Fibre', t.fibre, Prefs.fibreGoal, c.fibre),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            for (final (i, m) in meals.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: _mealTile(m))],
          ],
        ),
        if (entries.isNotEmpty) ...[
          const SizedBox(height: 16),
          AppCard(
            onTap: loadingVerdict ? null : _getVerdict,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_awesome, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(verdict == null ? 'How is my day going?' : 'Daily insight', style: context.type.titleMedium)),
                    if (loadingVerdict)
                      const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    else if (verdict == null)
                      Icon(Icons.chevron_right, color: c.muted),
                  ],
                ),
                if (verdict != null) ...[const SizedBox(height: 8), Text(verdict!, style: context.type.bodyMedium)],
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(days.any((d) => dayKey(d) == dayKey(DateTime.now())) ? 'This week' : 'Week of ${shortMonthDay(monday)}', style: context.type.titleMedium),
              const SizedBox(height: 2),
              Text('${week.length} of 7 days logged', style: context.type.bodySmall),
              const SizedBox(height: 14),
              Row(children: [for (final d in days) Expanded(child: _weekDay(d))]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _macro(String label, double value, double goal, Color color) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.type.titleMedium?.copyWith(fontSize: 14)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('${value.round()} / ${goal.round()}g', style: context.type.labelMedium?.copyWith(fontFeatures: tabular)),
        ),
        const SizedBox(height: 8),
        GoalBar(value, goal, color),
      ],
    ),
  );

  Widget _mealTile(String meal) {
    final kcal = Entry.total(date, entries.where((e) => e.meal == meal).toList()).kcal;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      onTap: kcal > 0 ? widget.onOpenLog : () => Navigator.push(context, MaterialPageRoute(builder: (_) => LogMealScreen(meal: meal))),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: context.c.meal(meal).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
            child: Icon(mealIcons[meal], color: context.c.meal(meal), size: 22),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(meal, style: context.type.titleMedium?.copyWith(fontSize: 12)),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(kcal > 0 ? '${kcal.round()} kcal' : '--', style: context.type.bodySmall),
          ),
        ],
      ),
    );
  }

  Widget _weekDay(DateTime d) {
    final c = context.c;
    final selected = dayKey(d) == date;
    final future = d.isAfter(dateOnly(DateTime.now()));
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: future ? null : () => selectedDay.value = d,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            Icon(Icons.check_circle, size: 26, color: week.containsKey(dayKey(d)) ? c.green : c.track),
            const SizedBox(height: 6),
            Text(
              shortDate(d)[0],
              style: context.type.bodySmall?.copyWith(color: selected ? c.ink : c.muted, fontWeight: selected ? FontWeight.w700 : FontWeight.w400),
            ),
          ],
        ),
      ),
    );
  }
}
