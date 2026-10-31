import 'package:flutter/material.dart';

import 'claude.dart';
import 'db.dart';
import 'log_meal.dart';
import 'ui.dart';

const _mealIcons = {
  'Breakfast': Icons.free_breakfast_outlined,
  'Lunch': Icons.lunch_dining_outlined,
  'Dinner': Icons.dinner_dining_outlined,
  'Snacks': Icons.cookie_outlined,
};

/// Selected-day pill that opens a date picker.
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
        onTap: () async {
          final now = DateTime.now();
          final picked = await showDatePicker(context: context, initialDate: day, firstDate: DateTime(2020), lastDate: now);
          if (picked != null) selectedDay.value = picked;
        },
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

class TodayScreen extends StatefulWidget {
  final VoidCallback onOpenLog, onOpenInsights;
  const TodayScreen({super.key, required this.onOpenLog, required this.onOpenInsights});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> with DiaryData {
  List<Entry> entries = [];
  Map<String, Entry> week = {};
  String? verdict;
  bool loadingVerdict = false;
  final days = List.generate(7, (i) => DateTime.now().subtract(Duration(days: 6 - i)));

  String get date => dayKey(selectedDay.value);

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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
    if (mounted) setState(() => loadingVerdict = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final t = Entry.total(date, entries);
    final h = DateTime.now().hour;
    final greeting = h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
    final name = Prefs.p.getString('name')?.trim() ?? '';
    final over = t.kcal > Prefs.kcalGoal;
    final within = week.values.where((e) => e.kcal <= Prefs.kcalGoal).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        if (name.isEmpty)
          Text(greeting, style: context.type.headlineSmall)
        else ...[
          Text('$greeting,', style: context.type.bodyLarge),
          Text('$name!', style: context.type.headlineSmall),
        ],
        const SizedBox(height: 12),
        const Align(alignment: Alignment.centerLeft, child: DayPill()),
        const SizedBox(height: 20),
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
                  color: over ? c.fat : c.green,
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
                    Icon(Icons.auto_awesome, size: 18, color: c.green),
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
          onTap: widget.onOpenInsights,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Weekly Progress', style: context.type.titleMedium),
              const SizedBox(height: 2),
              Text('$within of ${week.length} logged days within your goal', style: context.type.bodySmall?.copyWith(color: c.green)),
              const SizedBox(height: 14),
              Row(children: [for (final d in days) Expanded(child: _weekBar(d))]),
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
            decoration: BoxDecoration(color: context.c.track, borderRadius: BorderRadius.circular(12)),
            child: Icon(kcal > 0 ? _mealIcons[meal] : Icons.add, color: kcal > 0 ? context.c.meal(meal) : context.c.muted, size: 22),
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

  Widget _weekBar(DateTime d) {
    final c = context.c;
    final kcal = week[dayKey(d)]?.kcal ?? 0;
    final today = dayKey(d) == dayKey(DateTime.now());
    const full = 56.0;
    return Column(
      children: [
        Container(
          width: 16,
          height: full,
          alignment: Alignment.bottomCenter,
          decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(8)),
          child: kcal > 0
              ? Container(
                  height: (kcal / Prefs.kcalGoal).clamp(0.2, 1) * full,
                  decoration: BoxDecoration(color: kcal > Prefs.kcalGoal ? c.fat : c.green, borderRadius: BorderRadius.circular(8)),
                )
              : null,
        ),
        const SizedBox(height: 6),
        Text(
          shortDate(d)[0],
          style: context.type.bodySmall?.copyWith(color: today ? c.green : c.muted, fontWeight: today ? FontWeight.w700 : FontWeight.w400),
        ),
      ],
    );
  }
}
