import 'package:flutter/material.dart';

import 'db.dart';
import 'log_meal.dart';
import 'review.dart';
import 'today.dart';
import 'ui.dart';

class MealsScreen extends StatelessWidget {
  const MealsScreen({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 4), child: DayNav()),
      Expanded(
        child: DayPager(
          builder: (day) => DayLog(key: ValueKey(dayKey(day)), day: day),
        ),
      ),
    ],
  );
}

/// A day's log by meal. [embedded] shows just what was logged, to sit inside another scrolling list.
class DayLog extends StatefulWidget {
  final DateTime day;
  final bool embedded;
  const DayLog({super.key, required this.day, this.embedded = false});

  @override
  State<DayLog> createState() => _DayLogState();
}

class _DayLogState extends State<DayLog> with DiaryData {
  List<Entry> entries = [];

  @override
  Future<void> reload() async {
    final e = await Db.day(dayKey(widget.day));
    if (mounted) setState(() => entries = e);
  }

  Future<void> _saveMeal(String meal, List<Entry> items) async {
    final name = TextEditingController(text: meal);
    final saved = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Save as meal'),
        content: TextField(
          controller: name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, name.text.trim().isNotEmpty), child: const Text('Save')),
        ],
      ),
    );
    if (saved != true) return;
    await Db.addSavedFood(name.text.trim(), items);
    if (mounted) showToast(context, 'Saved to Meals');
  }

  List<Entry> _items(String meal) => entries.where((e) => e.meal == meal).toList();

  @override
  Widget build(BuildContext context) => widget.embedded
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final m in meals)
              if (_items(m).isNotEmpty) _meal(m, _items(m)),
          ],
        )
      : ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [for (final m in meals) _meal(m, _items(m))]);

  Widget _meal(String meal, List<Entry> items) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(mealIcons[meal], color: c.meal(meal), size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(meal, style: context.type.titleMedium)),
              Text('${Entry.total('', items).kcal.round()} kcal', style: context.type.labelLarge?.copyWith(fontFeatures: tabular)),
              if (!widget.embedded) ...[
                const SizedBox(width: 10),
                SquareButton(
                  Icons.add,
                  color: c.green,
                  tooltip: 'Add to $meal',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LogMealScreen(meal: meal))),
                ),
              ],
            ],
          ),
          if (items.isNotEmpty) ...[const SizedBox(height: 6), MacroLine(Entry.total('', items))],
          MealLog(items),
          if (items.isNotEmpty && !widget.embedded)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 40)),
                onPressed: () => _saveMeal(meal, items),
                child: const Text('Save as meal'),
              ),
            ),
          const SizedBox(height: 8),
          const Divider(),
        ],
      ),
    );
  }
}

/// Logged foods, with those logged as a meal collapsed into one row that opens it.
class MealLog extends StatelessWidget {
  final List<Entry> items;
  const MealLog(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    final rows = <String, List<Entry>>{};
    for (final e in items) {
      rows.putIfAbsent(e.group ?? 'entry-${e.id}', () => []).add(e);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows.values)
          row.first.group == null
              ? EntryRow(row.first)
              : FoodRow(
                  name: row.first.groupName ?? 'Meal',
                  portion: row.length == 1 ? '1 item' : '${row.length} items',
                  kcal: '${Entry.total('', row).kcal.round()} kcal',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LoggedMealScreen(group: row.first.group!, name: row.first.groupName ?? 'Meal'),
                    ),
                  ),
                  trailing: Icon(Icons.chevron_right, color: context.c.muted),
                ),
      ],
    );
  }
}

/// The foods inside a logged meal.
class LoggedMealScreen extends StatefulWidget {
  final String group, name;
  const LoggedMealScreen({super.key, required this.group, required this.name});

  @override
  State<LoggedMealScreen> createState() => _LoggedMealScreenState();
}

class _LoggedMealScreenState extends State<LoggedMealScreen> with DiaryData {
  List<Entry> items = [];

  @override
  Future<void> reload() async {
    final e = await Db.group(widget.group);
    if (!mounted) return;
    setState(() => items = e);
    if (e.isEmpty && ModalRoute.of(context)!.isCurrent) Navigator.pop(context);
  }

  Future<void> _remove() async {
    final removed = items;
    showToast(context, 'Removed ${widget.name}', onUndo: () => removed.forEach(Db.add));
    await Db.deleteGroup(widget.group);
  }

  @override
  Widget build(BuildContext context) {
    final t = Entry.total('', items);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name),
        actions: [IconButton(onPressed: _remove, tooltip: 'Remove meal', icon: const Icon(Icons.delete_outline))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(commas(t.kcal), style: context.type.displaySmall),
              const SizedBox(width: 6),
              Text('kcal', style: context.type.bodyLarge),
            ],
          ),
          const SizedBox(height: 6),
          MetaLine(t.macros),
          const SizedBox(height: 16),
          if (items.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final m in meals) ChoiceChip(label: Text(m), selected: items.first.meal == m, onSelected: (_) => Db.moveGroup(widget.group, m))],
            ),
          const SizedBox(height: 8),
          for (final e in items) EntryRow(e),
        ],
      ),
    );
  }
}
