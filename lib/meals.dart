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
          builder: (day) => _DayMeals(key: ValueKey(dayKey(day)), day: day),
        ),
      ),
    ],
  );
}

class _DayMeals extends StatefulWidget {
  final DateTime day;
  const _DayMeals({super.key, required this.day});

  @override
  State<_DayMeals> createState() => _DayMealsState();
}

class _DayMealsState extends State<_DayMeals> with DiaryData {
  List<Entry> entries = [];

  @override
  Future<void> reload() async {
    final e = await Db.day(dayKey(widget.day));
    if (mounted) setState(() => entries = e);
  }

  Future<void> _remove(Entry e) async {
    await Db.delete(e.id!);
    if (mounted) showToast(context, 'Removed ${e.name}', onUndo: () => Db.add(e));
  }

  Future<void> _edit(Entry e) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final updated = await showModalBottomSheet<Entry>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EditEntrySheet(entry: e, onRemove: () => _remove(e)),
    );
    if (updated != null) await Db.update(e.id!, updated);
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
    if (mounted) showToast(context, 'Saved to My Foods');
  }

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [for (final m in meals) _meal(m, entries.where((e) => e.meal == m).toList())]);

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
              const SizedBox(width: 10),
              SquareButton(
                Icons.add,
                color: c.green,
                tooltip: 'Add to $meal',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LogMealScreen(meal: meal))),
              ),
            ],
          ),
          for (final e in items)
            FoodRow(
              name: e.name,
              portion: '${e.grams.round()} g',
              kcal: '${e.kcal.round()} kcal',
              onTap: () => _edit(e),
              trailing: IconButton(
                onPressed: () => _edit(e),
                tooltip: 'Edit',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.more_vert, color: c.muted, size: 20),
              ),
            ),
          if (items.isNotEmpty)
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
