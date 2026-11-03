import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'db.dart';
import 'meals.dart';
import 'today.dart';
import 'ui.dart';

const _ranges = ['Day', 'Week', 'Month', 'Year'];

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int view = 0, range = 0;
  PageController pager = PageController();

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  void _setRange(int r) {
    final old = pager;
    setState(() {
      range = r;
      pager = PageController();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: Column(
          children: [
            Segments(const ['Calories', 'Macros'], selected: view, onChanged: (v) => setState(() => view = v)),
            const SizedBox(height: 10),
            Segments(_ranges, selected: range, onChanged: _setRange),
          ],
        ),
      ),
      // Swipe right for earlier periods; the current one is the last page.
      Expanded(
        child: PageView.builder(
          key: ValueKey(range),
          controller: pager,
          reverse: true,
          itemBuilder: (_, i) => _Period(
            key: ValueKey('$range-$i'),
            range: range,
            offset: i,
            macros: view == 1,
            onEarlier: () => pager.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
            onLater: () => pager.previousPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
          ),
        ),
      ),
    ],
  );
}

class _Bar {
  final String label, detail;
  final Entry? entry;
  final Color? color;
  final Map<String, double> byMeal;

  /// The logged days this bar covers.
  final List<DateTime> days;
  _Bar(this.label, this.detail, this.entry, {this.color, this.byMeal = const {}, this.days = const []});
}

class _Period extends StatefulWidget {
  final int range, offset;
  final bool macros;
  final VoidCallback onEarlier, onLater;
  const _Period({super.key, required this.range, required this.offset, required this.macros, required this.onEarlier, required this.onLater});

  @override
  State<_Period> createState() => _PeriodState();
}

class _PeriodState extends State<_Period> with DiaryData {
  List<Entry> entries = [];
  Map<String, Entry> totals = {};
  Map<String, Map<String, double>> mealKcal = {};
  double? previous;
  int? selected;

  DateTime get now => dateOnly(DateTime.now());

  /// First day of the period [back] periods before the current one, and its last day.
  (DateTime, DateTime) _bounds(int back) => switch (widget.range) {
    0 => (DateTime(now.year, now.month, now.day - back), DateTime(now.year, now.month, now.day - back)),
    1 => (DateTime(now.year, now.month, now.day - now.weekday + 1 - 7 * back), DateTime(now.year, now.month, now.day - now.weekday + 7 - 7 * back)),
    2 => (DateTime(now.year, now.month - back), DateTime(now.year, now.month - back + 1, 0)),
    _ => (DateTime(now.year - back), DateTime(now.year - back, 12, 31)),
  };

  (DateTime, DateTime) get bounds => _bounds(widget.offset);

  @override
  Future<void> reload() async {
    final (start, end) = bounds;
    final e = widget.range == 0 ? await Db.day(dayKey(start)) : <Entry>[];
    final t = widget.range == 0 ? <Entry>[] : await Db.dailyTotals(dayKey(start), dayKey(end));
    final mk = widget.range == 0 ? <String, Map<String, double>>{} : await Db.mealCalories(dayKey(start), dayKey(end));
    double? prev;
    if (widget.range > 0) {
      final (ps, pe) = _bounds(widget.offset + 1);
      final before = await Db.dailyTotals(dayKey(ps), dayKey(pe));
      if (before.isNotEmpty) prev = Entry.total('', before).kcal / before.length;
    }
    if (!mounted) return;
    setState(() {
      entries = e;
      totals = {for (final x in t) x.date: x};
      mealKcal = mk;
      previous = prev;
    });
  }

  String get _title {
    final (start, end) = bounds;
    return switch (widget.range) {
      0 => widget.offset == 0 ? 'Today' : (widget.offset == 1 ? 'Yesterday' : shortDate(start)),
      1 => widget.offset == 0 ? 'This week' : (widget.offset == 1 ? 'Last week' : '${shortMonthDay(start)} to ${shortMonthDay(end)}'),
      2 => '${longMonths[start.month - 1]} ${start.year}',
      _ => '${start.year}',
    };
  }

  Entry _average(List<Entry> rows) {
    final t = Entry.total('', rows);
    return t.scaledBy(rows.isEmpty ? 0 : 1 / rows.length);
  }

  List<_Bar> _bars(Palette c) {
    final (start, end) = bounds;
    switch (widget.range) {
      case 0:
        return [
          for (final m in meals)
            () {
              final items = entries.where((e) => e.meal == m).toList();
              return _Bar(m, m, items.isEmpty ? null : Entry.total('', items), color: c.meal(m));
            }(),
        ];
      case 1:
        return [
          for (var i = 0; i < 7; i++)
            () {
              final d = DateTime(start.year, start.month, start.day + i);
              final e = totals[dayKey(d)];
              return _Bar(shortDate(d)[0], shortDate(d), e, byMeal: mealKcal[dayKey(d)] ?? const {}, days: [d]);
            }(),
        ];
      case 2:
        return [
          for (var i = 1; i <= end.day; i++)
            () {
              final d = DateTime(start.year, start.month, i);
              final e = totals[dayKey(d)];
              return _Bar(i == 1 || i % 5 == 0 ? '$i' : '', shortDate(d), e, byMeal: mealKcal[dayKey(d)] ?? const {}, days: [d]);
            }(),
        ];
      default:
        return [
          for (var m = 1; m <= 12; m++)
            () {
              final rows = totals.values.where((e) => DateTime.parse(e.date).month == m).toList();
              final e = rows.isEmpty ? null : _average(rows);
              final byMeal = <String, double>{};
              for (final r in rows) {
                (mealKcal[r.date] ?? const <String, double>{}).forEach((meal, kcal) => byMeal[meal] = (byMeal[meal] ?? 0) + kcal / rows.length);
              }
              return _Bar(longMonths[m - 1][0], '${longMonths[m - 1]} daily average', e, byMeal: byMeal, days: [for (final r in rows) DateTime.parse(r.date)]);
            }(),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final day = widget.range == 0;
    final (start, end) = bounds;
    final elapsed = (end.isAfter(now) ? now : end).difference(start).inDays + 1;
    final summary = day ? Entry.total('', entries) : _average(totals.values.toList());
    final logged = day ? entries.isNotEmpty : totals.isNotEmpty;
    final bars = _bars(c);
    final pick = selected != null && selected! < bars.length ? bars[selected!] : null;
    final periodName = ['', 'last week', 'last month', 'last year'][widget.range];
    final change = previous == null || !logged ? null : (summary.kcal - previous!) / previous! * 100;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Row(
          children: [
            SquareButton(Icons.chevron_left, tooltip: 'Earlier', onTap: widget.onEarlier),
            Expanded(
              child: Text(_title, textAlign: TextAlign.center, style: context.type.titleMedium),
            ),
            SquareButton(Icons.chevron_right, tooltip: 'Later', onTap: widget.offset == 0 ? null : widget.onLater),
          ],
        ),
        const SizedBox(height: 10),
        if (!widget.macros) ...[
          if (!day) Text('Daily average', style: context.type.labelMedium),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(commas(summary.kcal), style: context.type.displaySmall),
              const SizedBox(width: 6),
              Text(day ? 'of ${commas(Prefs.kcalGoal)} kcal' : 'kcal', style: context.type.bodyLarge),
            ],
          ),
          if (!day) ...[
            const SizedBox(height: 2),
            Text('${totals.length} of $elapsed days logged', style: context.type.bodySmall),
            if (change != null) Text('${change.abs().round()}% ${change < 0 ? 'less' : 'more'} than $periodName', style: context.type.bodySmall),
          ],
        ] else if (!day)
          Text('${totals.length} of $elapsed days logged', style: context.type.bodySmall),
        const SizedBox(height: 16),
        _chart(bars, c),
        const SizedBox(height: 10),
        if (widget.macros) ...[_macroLegend(c), const SizedBox(height: 12)],
        if (day && widget.macros) ...[_mealMacros(c), const SizedBox(height: 12)],
        if (day) _mealFoods(meals[selected ?? 0]),
        if (!day && !widget.macros) ...[
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final meal in meals)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: c.meal(meal), shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Text(meal, style: context.type.bodySmall),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (!day && pick != null)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(pick.detail, style: context.type.titleMedium)),
                    Text(
                      pick.entry == null ? 'Nothing logged' : '${commas(pick.entry!.kcal)} kcal',
                      style: context.type.labelLarge?.copyWith(fontFeatures: tabular),
                    ),
                  ],
                ),
                if (pick.entry != null) ...[
                  const SizedBox(height: 6),
                  MetaLine(pick.entry!.macros),
                  for (final d in pick.days) ...[
                    if (pick.days.length > 1) ...[const SizedBox(height: 16), Text(shortDate(d), style: context.type.titleLarge)],
                    DayLog(key: ValueKey(dayKey(d)), day: d, embedded: true),
                  ],
                ],
              ],
            ),
          ),
        const SizedBox(height: 12),
        if (widget.macros)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(day ? 'Total' : 'Daily averages', style: context.type.titleMedium),
                const SizedBox(height: 4),
                _macroRow('Protein', summary.protein, Prefs.proteinGoal, c.protein),
                _macroRow('Carbs', summary.carbs, Prefs.carbGoal, c.carbs),
                _macroRow('Fat', summary.fat, Prefs.fatGoal, c.fat),
                _macroRow('Fibre', summary.fibre, Prefs.fibreGoal, c.fibre),
              ],
            ),
          ),
        if (!day && !logged && !widget.macros)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Nothing logged',
              textAlign: TextAlign.center,
              style: context.type.bodyMedium?.copyWith(color: c.muted),
            ),
          ),
      ],
    );
  }

  Widget _macroLegend(Palette c) => Wrap(
    spacing: 14,
    runSpacing: 4,
    children: [
      for (final (label, color) in [('Protein', c.protein), ('Carbs', c.carbs), ('Fat', c.fat), ('Fibre', c.fibre)])
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(label, style: context.type.bodySmall),
          ],
        ),
    ],
  );

  /// Protein, carbs, fat and fibre of breakfast, lunch, snacks and dinner side by side.
  Widget _mealMacros(Palette c) {
    final head = context.type.labelMedium?.copyWith(fontWeight: FontWeight.w600);
    final cell = context.type.labelMedium?.copyWith(fontFeatures: tabular);
    Widget row(String label, Color? color, List<String> values, {TextStyle? style}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                if (color != null) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(child: Text(label, style: style ?? context.type.labelLarge)),
              ],
            ),
          ),
          for (final v in values) Expanded(flex: 2, child: Text(v, textAlign: TextAlign.end, style: style ?? cell)),
        ],
      ),
    );
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        children: [
          row('', null, const ['Protein', 'Carbs', 'Fat', 'Fibre'], style: head),
          for (final m in meals)
            () {
              final items = entries.where((e) => e.meal == m).toList();
              final t = Entry.total('', items);
              return row(m, c.meal(m), items.isEmpty ? const ['-', '-', '-', '-'] : ['${t.protein.round()} g', '${t.carbs.round()} g', '${t.fat.round()} g', '${fibreText(t.fibre)} g']);
            }(),
        ],
      ),
    );
  }

  Widget _mealFoods(String meal) {
    final c = context.c;
    final items = entries.where((e) => e.meal == meal).toList();
    final total = Entry.total('', items);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(mealIcons[meal], color: c.meal(meal), size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(meal, style: context.type.titleMedium)),
              Text('${total.kcal.round()} kcal', style: context.type.labelLarge?.copyWith(fontFeatures: tabular)),
            ],
          ),
          if (items.isNotEmpty) ...[const SizedBox(height: 6), MacroLine(total)],
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('Nothing logged for $meal', style: context.type.labelMedium),
            ),
          MealLog(items),
        ],
      ),
    );
  }

  Widget _chart(List<_Bar> bars, Palette c) {
    final macros = widget.macros;
    final day = widget.range == 0;
    final axis = context.type.bodySmall?.copyWith(fontFeatures: tabular);
    double value(_Bar b) => b.entry == null ? 0 : (macros ? b.entry!.protein + b.entry!.carbs + b.entry!.fat + b.entry!.fibre : b.entry!.kcal);
    final goal = !macros && !day ? Prefs.kcalGoal : null;
    // Fits the tallest bar on every range and device, in at most four gridlines.
    final peak = [macros ? 100.0 : 500.0, ...bars.map(value)].reduce(max) * 1.15;
    final step = [10.0, 25.0, 50.0, 100.0, 200.0, 250.0, 500.0, 1000.0, 1500.0, 2000.0, 2500.0].firstWhere((s) => s * 4 >= peak, orElse: () => 5000);
    final maxY = (peak / step).ceil() * step;
    const reserved = 40.0;
    final width = day ? 44.0 : (widget.range == 1 ? 18.0 : (widget.range == 2 ? 6.0 : 14.0));
    final showValues = widget.range < 2;
    // Macros always stack by macro; calories over a week, month or year stack by meal.
    List<(double, Color)>? stack(_Bar b) => macros
        ? (b.entry == null ? null : [(b.entry!.protein, c.protein), (b.entry!.carbs, c.carbs), (b.entry!.fat, c.fat), (b.entry!.fibre, c.fibre)])
        : (day ? null : [for (final m in meals) (b.byMeal[m] ?? 0, c.meal(m))]);
    // On Day, the chosen meal stands out; the rest step back.
    Color tone(Color? color, int i) => (color ?? c.green).withValues(alpha: day && i != (selected ?? 0) ? 0.35 : 1);

    return SizedBox(
      height: 220,
      child: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Taps only: horizontal drags stay free for swiping between periods.
          onTapDown: (d) {
            final i = ((d.localPosition.dx - reserved) / (box.maxWidth - reserved) * bars.length).floor();
            if (i >= 0 && i < bars.length) setState(() => selected = i);
          },
          child: IgnorePointer(
            child: BarChart(
              duration: Duration.zero,
              BarChartData(
                maxY: maxY,
                alignment: BarChartAlignment.spaceAround,
                barTouchData: BarTouchData(
                  enabled: false,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => Colors.transparent,
                    tooltipPadding: EdgeInsets.zero,
                    tooltipMargin: 2,
                    getTooltipItem: (group, _, rod, _) => BarTooltipItem('${rod.toY.round()}', axis ?? const TextStyle()),
                  ),
                ),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: step,
                  getDrawingHorizontalLine: (_) => FlLine(color: c.border, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    if (goal != null && goal <= maxY) HorizontalLine(y: goal, color: c.muted, strokeWidth: 1, dashArray: [4, 4]),
                  ],
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: reserved,
                      interval: step,
                      getTitlesWidget: (v, _) =>
                          Text(macros ? '${v.round()}g' : (v >= 1000 ? '${(v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}k' : '${v.round()}'), style: axis),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 1,
                      reservedSize: 26,
                      getTitlesWidget: (v, _) => Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(bars[v.toInt()].label, style: axis),
                      ),
                    ),
                  ),
                ),
                barGroups: [
                  for (final (i, b) in bars.indexed)
                    BarChartGroupData(
                      x: i,
                      showingTooltipIndicators: showValues && value(b) > 0 ? [0] : [],
                      barRods: [
                        if (stack(b) != null && value(b) > 0)
                          BarChartRodData(
                            toY: value(b),
                            width: width,
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(width > 10 ? 5 : 2),
                            rodStackItems: () {
                              var from = 0.0;
                              return [
                                for (final (amount, color) in stack(b)!)
                                  if (amount > 0) BarChartRodStackItem(from, from += amount, tone(color, i)),
                              ];
                            }(),
                          )
                        else
                          BarChartRodData(toY: value(b), width: width, color: tone(b.color, i), borderRadius: BorderRadius.circular(width > 10 ? 5 : 2)),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _macroRow(String label, double value, double goal, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Column(
      children: [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: context.type.labelLarge)),
            Text('${value.round()} / ${goal.round()}g', style: context.type.labelMedium?.copyWith(fontFeatures: tabular)),
            const SizedBox(width: 12),
            Text('${goal <= 0 ? 0 : (value / goal * 100).round()}%', style: context.type.labelLarge?.copyWith(fontFeatures: tabular)),
          ],
        ),
        const SizedBox(height: 8),
        GoalBar(value, goal, color, height: 8),
      ],
    ),
  );
}
