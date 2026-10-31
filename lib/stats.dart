import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'db.dart';
import 'ui.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> with DiaryData {
  int view = 0, range = 0;
  Map<String, Entry> totals = {};
  double? previousAverage;

  int get span => range == 0 ? 7 : 30;
  DateTime _ago(int d) => DateTime.now().subtract(Duration(days: d));
  List<String> get days => List.generate(span, (i) => dayKey(_ago(span - 1 - i)));

  @override
  Future<void> reload() async {
    final now = await Db.dailyTotals(days.first, days.last);
    final before = await Db.dailyTotals(dayKey(_ago(span * 2 - 1)), dayKey(_ago(span)));
    if (!mounted) return;
    setState(() {
      totals = {for (final e in now) e.date: e};
      previousAverage = before.isEmpty ? null : Entry.total('', before).kcal / before.length;
    });
  }

  void _setRange(int r) {
    setState(() => range = r);
    reload();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
    children: [
      Segments(const ['Calories', 'Macros'], selected: view, onChanged: (v) => setState(() => view = v)),
      const SizedBox(height: 10),
      Segments(const ['Week', 'Month'], selected: range, onChanged: _setRange),
      const SizedBox(height: 16),
      if (view == 0) ..._calories() else _macros(),
    ],
  );

  List<Widget> _calories() {
    final c = context.c;
    final logged = totals.values.toList();
    final n = logged.isEmpty ? 1 : logged.length;
    final average = Entry.total('', logged).kcal / n;
    final maxY = ([Prefs.kcalGoal, ...logged.map((e) => e.kcal)].reduce((a, b) => a > b ? a : b) * 1.1 / 500).ceil() * 500.0;
    final axis = context.type.bodySmall?.copyWith(fontFeatures: tabular);
    final period = range == 0 ? 'last week' : 'last month';
    final change = previousAverage == null || logged.isEmpty ? null : (average - previousAverage!) / previousAverage! * 100;
    final d = days;
    return [
      Text('Average', style: context.type.labelMedium),
      const SizedBox(height: 2),
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(commas(average), style: context.type.displaySmall),
          const SizedBox(width: 6),
          Text('kcal', style: context.type.bodyLarge),
        ],
      ),
      const SizedBox(height: 2),
      Text(
        change == null
            ? '${logged.length} of $span days logged'
            : '${change.abs().round()}% ${change < 0 ? 'less' : 'more'} than $period, ${logged.length} of $span days logged',
        style: context.type.bodySmall?.copyWith(color: c.green),
      ),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerRight,
        child: Text('Goal ${commas(Prefs.kcalGoal)}', style: axis?.copyWith(color: c.flame)),
      ),
      const SizedBox(height: 8),
      SizedBox(
        height: 210,
        child: BarChart(
          BarChartData(
            maxY: maxY,
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: maxY / 3,
              getDrawingHorizontalLine: (_) => FlLine(color: c.border, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            extraLinesData: ExtraLinesData(
              horizontalLines: [
                HorizontalLine(y: Prefs.kcalGoal, color: c.flame, strokeWidth: 1, dashArray: [4, 4]),
              ],
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 40,
                  interval: maxY / 3,
                  getTitlesWidget: (v, _) => Text(v == 0 ? '0' : '${(v / 1000).toStringAsFixed(1)}k', style: axis),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  getTitlesWidget: (v, _) {
                    final i = v.toInt();
                    if (range == 0) return Text(shortDate(DateTime.parse(d[i]))[0], style: axis);
                    return Text(i % 5 == 4 ? d[i].substring(8) : '', style: axis);
                  },
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < span; i++)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: totals[d[i]]?.kcal ?? 0,
                      width: range == 0 ? 16 : 5,
                      color: (totals[d[i]]?.kcal ?? 0) > Prefs.kcalGoal ? c.fat : c.green,
                      borderRadius: BorderRadius.circular(range == 0 ? 6 : 2),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      AppCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('By day', style: context.type.titleMedium),
            const SizedBox(height: 4),
            for (final day in d.reversed.where((x) => totals[x] != null || range == 0))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(shortDate(DateTime.parse(day)), style: context.type.labelLarge),
                          if (totals[day] != null) ...[const SizedBox(height: 2), MetaLine(totals[day]!.macros)],
                        ],
                      ),
                    ),
                    Text(
                      totals[day] == null ? 'Not logged' : '${commas(totals[day]!.kcal)} kcal',
                      style: context.type.labelLarge?.copyWith(fontFeatures: tabular),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _macros() {
    final c = context.c;
    final logged = totals.values.toList();
    final n = logged.isEmpty ? 1 : logged.length;
    final avg = Entry.total('', logged);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Daily Averages', style: context.type.titleMedium),
          const SizedBox(height: 2),
          Text('${logged.length} of $span days logged', style: context.type.bodySmall),
          const SizedBox(height: 12),
          _macroRow('Protein', avg.protein / n, Prefs.proteinGoal, c.protein),
          _macroRow('Carbs', avg.carbs / n, Prefs.carbGoal, c.carbs),
          _macroRow('Fat', avg.fat / n, Prefs.fatGoal, c.fat),
        ],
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
