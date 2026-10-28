import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'db.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final days = List.generate(7, (i) => dayKey(DateTime.now().subtract(Duration(days: 6 - i))));
  Map<String, Entry> totals = {};

  @override
  void initState() {
    super.initState();
    Db.dailyTotals(days.first, days.last).then((t) => setState(() => totals = {for (final e in t) e.date: e}));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final logged = totals.values.toList();
    final avg = Entry.total('', logged);
    final n = logged.isEmpty ? 1 : logged.length;
    final maxY = ([Prefs.kcalGoal, ...logged.map((e) => e.kcal)].reduce((a, b) => a > b ? a : b) * 1.1 / 500).ceil() * 500.0;

    final title = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 16),
                  child: Text('Calories · last 7 days', style: title),
                ),
                SizedBox(
                  height: 220,
                  child: BarChart(
                    BarChartData(
                      maxY: maxY,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      extraLinesData: ExtraLinesData(
                        horizontalLines: [
                          HorizontalLine(y: Prefs.kcalGoal, color: cs.outline, dashArray: [4, 4]),
                        ],
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
                        bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, _) => Text(days[v.toInt()].substring(8)))),
                      ),
                      barGroups: [
                        for (var i = 0; i < 7; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: totals[days[i]]?.kcal ?? 0,
                                width: 18,
                                color: (totals[days[i]]?.kcal ?? 0) > Prefs.kcalGoal ? cs.error : cs.primary,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Column(
            children: [
              ListTile(
                title: Text('Daily average', style: title),
                subtitle: Text('${logged.length} of 7 days logged'),
              ),
              ListTile(title: const Text('Calories'), trailing: Text('${(avg.kcal / n).round()} / ${Prefs.kcalGoal.round()} kcal')),
              ListTile(title: const Text('Protein'), trailing: Text('${(avg.protein / n).round()} / ${Prefs.proteinGoal.round()} g')),
              ListTile(title: const Text('Carbs'), trailing: Text('${(avg.carbs / n).round()} g')),
              ListTile(title: const Text('Fat'), trailing: Text('${(avg.fat / n).round()} g')),
            ],
          ),
        ),
        Card(
          child: Column(
            children: [
              ListTile(title: Text('By day', style: title)),
              for (final d in days.reversed)
                ListTile(
                  dense: true,
                  title: Text(d),
                  subtitle: totals[d] == null ? null : Text(totals[d]!.macros),
                  trailing: Text(totals[d] == null ? '—' : '${totals[d]!.kcal.round()} kcal'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
