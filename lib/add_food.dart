import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'db.dart';

List<Map<String, dynamic>>? _foods;

class AddFoodScreen extends StatefulWidget {
  final String date, meal;
  const AddFoodScreen({super.key, required this.date, required this.meal});

  @override
  State<AddFoodScreen> createState() => _AddFoodScreenState();
}

class _AddFoodScreenState extends State<AddFoodScreen> {
  String query = '';

  @override
  void initState() {
    super.initState();
    if (_foods == null) {
      rootBundle.loadString('assets/foods.json').then((s) => setState(() => _foods = List<Map<String, dynamic>>.from(jsonDecode(s))));
    }
  }

  Future<void> _pick(Map<String, dynamic> food) async {
    final entry = await showModalBottomSheet<Entry>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PortionSheet(food: food, date: widget.date, meal: widget.meal),
    );
    if (entry == null) return;
    await Db.add(entry);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final results = (_foods ?? []).where((f) => (f['n'] as String).toLowerCase().contains(query.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          style: TextStyle(color: Theme.of(context).colorScheme.onPrimary),
          cursorColor: Theme.of(context).colorScheme.onPrimary,
          decoration: InputDecoration(
            hintText: 'Search food',
            hintStyle: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.7)),
            border: InputBorder.none,
          ),
          onChanged: (v) => setState(() => query = v),
        ),
      ),
      body: ListView(
        children: [for (final f in results) ListTile(title: Text(f['n']), subtitle: Text('${f['k']} kcal / 100 g'), onTap: () => _pick(f))],
      ),
    );
  }
}

class _PortionSheet extends StatefulWidget {
  final Map<String, dynamic> food;
  final String date, meal;
  const _PortionSheet({required this.food, required this.date, required this.meal});

  @override
  State<_PortionSheet> createState() => _PortionSheetState();
}

class _PortionSheetState extends State<_PortionSheet> {
  late final Map<String, num> units = {'g': 1, ...Map<String, num>.from(widget.food['s'])};
  late String unit = units.keys.length > 1 ? units.keys.elementAt(1) : 'g';
  late final qty = TextEditingController(text: unit == 'g' ? '100' : '1');

  Entry get entry {
    final f = widget.food;
    return Entry(
      date: widget.date,
      meal: widget.meal,
      name: f['n'],
      grams: 100,
      kcal: (f['k'] as num).toDouble(),
      protein: (f['p'] as num).toDouble(),
      carbs: (f['c'] as num).toDouble(),
      fat: (f['f'] as num).toDouble(),
    ).scaled((double.tryParse(qty.text) ?? 0) * units[unit]!);
  }

  @override
  Widget build(BuildContext context) {
    final e = entry;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.food['n'], style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final u in units.keys)
                ChoiceChip(
                  label: Text(u == 'g' ? 'grams' : '$u (${units[u]} g)'),
                  selected: unit == u,
                  onSelected: (_) => setState(() {
                    unit = u;
                    qty.text = u == 'g' ? '100' : '1';
                  }),
                ),
            ],
          ),
          TextField(
            controller: qty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Quantity', suffixText: unit),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Text('${e.grams.round()} g · ${e.kcal.round()} kcal\n${e.macros}', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: e.grams > 0 ? () => Navigator.pop(context, e) : null, child: const Text('Add')),
        ],
      ),
    );
  }
}
