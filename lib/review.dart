import 'package:flutter/material.dart';

import 'db.dart';
import 'log_meal.dart';
import 'ui.dart';

/// Keeps a food in Favorites from wherever it appears.
class FavoriteStar extends StatelessWidget {
  final Map<String, dynamic> food;
  const FavoriteStar(this.food, {super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: Db.favoriteNames,
    builder: (context, names, _) {
      final name = food['n'] as String;
      final on = names.contains(name.toLowerCase());
      return IconButton(
        onPressed: () async {
          if (on) {
            await Db.removeFavorite(name);
            if (context.mounted) showToast(context, 'Removed from favorites', onUndo: () => Db.addFavorite(food));
          } else {
            await Db.addFavorite(food);
            if (context.mounted) showToast(context, 'Added to favorites');
          }
        },
        tooltip: '${on ? 'Remove' : 'Save'} $name ${on ? 'from' : 'to'} favorites',
        visualDensity: VisualDensity.compact,
        icon: Icon(on ? Icons.star_rounded : Icons.star_outline_rounded, size: 22, color: on ? context.c.green : context.c.muted),
      );
    },
  );
}

/// Opens the portion editor with every serving this food has.
Future<Entry?> editPortion(BuildContext context, Entry e, {required VoidCallback onRemove, bool showMeal = true}) async {
  final favorite = (await Db.favorites()).where((f) => (f['n'] as String).toLowerCase() == e.name.toLowerCase()).firstOrNull;
  if (!context.mounted) return null;
  return showModalBottomSheet<Entry>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => EditEntrySheet(entry: e, units: servingsFor(e.name, favorite?['s']), showMeal: showMeal, onRemove: onRemove),
  );
}

/// A logged food, with its favorite star and portion editing.
class EntryRow extends StatelessWidget {
  final Entry entry;
  const EntryRow(this.entry, {super.key});

  Future<void> _edit(BuildContext context) async {
    final e = entry;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final updated = await editPortion(
      context,
      e,
      showMeal: e.group == null,
      onRemove: () async {
        await Db.delete(e.id!);
        if (context.mounted) showToast(context, 'Removed ${e.name}', onUndo: () => Db.add(e));
      },
    );
    if (updated != null) await Db.update(e.id!, updated);
  }

  @override
  Widget build(BuildContext context) => FoodRow(
    name: entry.name,
    portion: '${entry.grams.round()} g',
    kcal: '${entry.kcal.round()} kcal',
    onTap: () => _edit(context),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (entry.grams > 0) FavoriteStar(entry.asFood),
        IconButton(
          onPressed: () => _edit(context),
          tooltip: 'Edit portion',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.edit_outlined, color: context.c.muted, size: 20),
        ),
      ],
    ),
  );
}

/// Edits a list of foods before logging it, or builds a saved meal when [mealName] is set.
class ReviewScreen extends StatefulWidget {
  final List<Entry> items;
  final String meal;
  final String? mealName;
  final int? savedId;
  const ReviewScreen({super.key, required this.items, required this.meal, this.mealName, this.savedId});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final items = [...widget.items];
  late final name = TextEditingController(text: widget.mealName);

  bool get editor => widget.mealName != null;

  Future<void> _addFoods() async {
    final added = await Navigator.push<List<Entry>>(context, MaterialPageRoute(builder: (_) => LogMealScreen(meal: widget.meal, picking: true)));
    if (added == null) return;
    setState(() => items.addAll(added));
  }

  Future<void> _editFood(Entry e) async {
    final edited = await Navigator.push<Entry>(context, MaterialPageRoute(builder: (_) => FoodFormScreen(food: e)));
    if (edited != null) setState(() => items[items.indexOf(e)] = edited);
  }

  Future<void> _editPortion(Entry e) async {
    final edited = await editPortion(context, e, showMeal: false, onRemove: () => setState(() => items.remove(e)));
    if (edited != null && mounted) setState(() => items[items.indexOf(e)] = edited);
  }

  Future<void> _finish(List<Entry> list) async {
    if (editor) {
      final id = widget.savedId, n = name.text.trim();
      await (id == null ? Db.addSavedFood(n, list) : Db.updateSavedFood(id, n, list));
    }
    if (mounted) Navigator.pop(context, list);
  }

  Future<void> _delete() async {
    await Db.deleteSavedFood(widget.savedId!);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Entry.total('', items);
    final ready = items.isNotEmpty && (!editor || name.text.trim().isNotEmpty);
    return Scaffold(
      appBar: AppBar(
        title: Text(editor ? (widget.savedId == null ? 'Create meal' : 'Edit meal') : 'Review'),
        actions: [if (widget.savedId != null) IconButton(onPressed: _delete, tooltip: 'Delete meal', icon: const Icon(Icons.delete_outline))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          if (editor)
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Meal name'),
              onChanged: (_) => setState(() {}),
            )
          else
            Text('Check the foods before they go in your diary. Tap a food to edit it.', style: context.type.bodyLarge),
          const SizedBox(height: 16),
          Divider(color: context.c.border),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(editor ? 'Add the foods in this meal' : 'No food detected', textAlign: TextAlign.center, style: context.type.bodyLarge),
            ),
          for (final e in items) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => _editFood(e),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Flexible(child: Text(e.name, style: context.type.titleMedium)),
                                const SizedBox(width: 6),
                                Icon(Icons.edit_outlined, size: 16, color: context.c.muted),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (e.grams > 0) FavoriteStar(e.asFood),
                      IconButton(
                        onPressed: () => setState(() => items.remove(e)),
                        tooltip: 'Remove',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: MetaLine(['${e.kcal.round()} kcal', ...e.macros])),
                      const SizedBox(width: 12),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(84, 44), padding: const EdgeInsets.symmetric(horizontal: 12)),
                        onPressed: e.grams > 0 ? () => _editPortion(e) : null,
                        child: Text('${e.grams.round()} g', style: const TextStyle(fontFeatures: tabular)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _addFoods,
            icon: Icon(Icons.add, size: 18, color: context.c.green),
            label: const Text('Add food'),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.of(context).viewInsets.bottom + 16),
          child: FilledButton(onPressed: ready ? () => _finish(items) : null, child: Text(editor ? 'Save meal' : 'Add ${t.kcal.round()} kcal')),
        ),
      ),
    );
  }
}

/// Change a logged item's portion or meal, or remove it.
class EditEntrySheet extends StatefulWidget {
  final Entry entry;
  final Map<String, num> units;
  final bool showMeal;
  final VoidCallback onRemove;
  const EditEntrySheet({super.key, required this.entry, required this.units, required this.onRemove, this.showMeal = true});

  @override
  State<EditEntrySheet> createState() => _EditEntrySheetState();
}

class _EditEntrySheetState extends State<EditEntrySheet> {
  late double grams = widget.entry.grams;
  late String meal = widget.entry.meal;

  // An item logged without a weight can't be rescaled, so its values stay as they are.
  Entry get updated {
    final e = widget.entry;
    return Entry.fromMap({...(e.grams > 0 ? e.scaled(grams) : e).toMap(), 'meal': meal});
  }

  @override
  Widget build(BuildContext context) {
    final e = updated;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 24, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(e.name, style: context.type.headlineSmall),
          if (widget.entry.grams > 0) ...[
            const SizedBox(height: 20),
            ServingPicker(units: widget.units, grams: grams, onChanged: (g) => setState(() => grams = g)),
          ],
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('${e.kcal.round()}', style: context.type.displaySmall),
              const SizedBox(width: 8),
              Text('kcal', style: context.type.bodyLarge),
            ],
          ),
          const SizedBox(height: 6),
          MetaLine(e.macros),
          // A food inside a logged meal moves with that meal.
          if (widget.showMeal) ...[
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final m in meals) ChoiceChip(label: Text(m), selected: meal == m, onSelected: (_) => setState(() => meal = m))],
            ),
          ],
          const SizedBox(height: 24),
          Row(
            children: [
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onRemove();
                },
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(onPressed: e.grams > 0 || widget.entry.grams == 0 ? () => Navigator.pop(context, e) : null, child: const Text('Save')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
