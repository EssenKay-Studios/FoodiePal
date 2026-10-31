import 'package:flutter/material.dart';

import 'db.dart';
import 'ui.dart';

const _activity = {'Sedentary': 1.2, 'Light': 1.375, 'Moderate': 1.55, 'Very active': 1.725};
const _goal = {'Lose': -500, 'Maintain': 0, 'Gain': 300};
const _goalCards = [
  ('Lose', 'Lose weight', 'Create a calorie deficit', Icons.local_fire_department),
  ('Maintain', 'Maintain weight', 'Keep a healthy balance', Icons.balance),
  ('Gain', 'Gain weight', 'Build muscle and strength', Icons.fitness_center),
];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final p = Prefs.p;
  late final name = TextEditingController(text: p.getString('name'));
  late final height = TextEditingController(text: p.getString('height'));
  late final weight = TextEditingController(text: p.getString('weight'));
  late final age = TextEditingController(text: p.getString('age'));
  late final kcal = TextEditingController(text: Prefs.kcalGoal.round().toString());
  late final protein = TextEditingController(text: Prefs.proteinGoal.round().toString());
  late final apiKey = TextEditingController(text: Prefs.apiKey);
  late String sex = p.getString('sex') ?? 'Male';
  late String activity = p.getString('activity') ?? 'Light';
  late String goal = p.getString('goal') ?? 'Maintain';

  // Mifflin-St Jeor BMR x activity, adjusted for goal; protein 1.6 g/kg.
  void _calculate() {
    final h = double.tryParse(height.text), w = double.tryParse(weight.text), a = double.tryParse(age.text);
    if (h == null || w == null || a == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter height, weight and age')));
      return;
    }
    final bmr = 10 * w + 6.25 * h - 5 * a + (sex == 'Male' ? 5 : -161);
    setState(() {
      kcal.text = (bmr * _activity[activity]! + _goal[goal]!).round().toString();
      protein.text = (w * 1.6).round().toString();
    });
  }

  Future<void> _save() async {
    await Future.wait([
      p.setString('name', name.text.trim()),
      p.setString('height', height.text),
      p.setString('weight', weight.text),
      p.setString('age', age.text),
      p.setString('sex', sex),
      p.setString('activity', activity),
      p.setString('goal', goal),
      p.setString('apiKey', apiKey.text.trim()),
      if (double.tryParse(kcal.text) != null) p.setDouble('kcalGoal', double.parse(kcal.text)),
      if (double.tryParse(protein.text) != null) p.setDouble('proteinGoal', double.parse(protein.text)),
    ]);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
  }

  Widget _field(TextEditingController c, String label, String suffix) => Expanded(
    child: TextField(
      controller: c,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label, suffixText: suffix),
    ),
  );

  Widget _choice(String label, Iterable<String> options, String value, ValueChanged<String> onChanged) => DropdownButtonFormField<String>(
    initialValue: value,
    style: context.type.bodyLarge?.copyWith(color: context.c.ink),
    decoration: InputDecoration(labelText: label),
    items: [for (final o in options) DropdownMenuItem(value: o, child: Text(o))],
    onChanged: (v) => setState(() => onChanged(v!)),
  );

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(title, style: context.type.titleLarge),
        ...children,
      ],
    ),
  );

  Widget _goalCard((String, String, String, IconData) g) {
    final c = context.c;
    final selected = goal == g.$1;
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: selected ? c.green : c.border, width: selected ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => goal = g.$1),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(g.$4, color: g.$1 == 'Lose' ? c.flame : (g.$1 == 'Maintain' ? c.green : c.carbs), size: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.$2, style: context.type.titleMedium),
                    const SizedBox(height: 2),
                    Text(g.$3, style: context.type.labelMedium),
                  ],
                ),
              ),
              if (selected) Icon(Icons.check_circle, color: c.green, size: 22),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
    children: [
      _section('My Goal', [for (final g in _goalCards) _goalCard(g)]),
      _section('About you', [
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        Row(
          children: [
            _field(height, 'Height', 'cm'),
            const SizedBox(width: 12),
            _field(weight, 'Weight', 'kg'),
            const SizedBox(width: 12),
            _field(age, 'Age', 'yrs'),
          ],
        ),
        Segments(const ['Male', 'Female'], selected: sex == 'Male' ? 0 : 1, onChanged: (i) => setState(() => sex = i == 0 ? 'Male' : 'Female')),
        _choice('Activity', _activity.keys, activity, (v) => activity = v),
        OutlinedButton.icon(onPressed: _calculate, icon: const Icon(Icons.calculate_outlined, size: 18), label: const Text('Calculate my goals')),
      ]),
      _section('Daily targets', [
        Row(children: [_field(kcal, 'Calories', 'kcal'), const SizedBox(width: 12), _field(protein, 'Protein', 'g')]),
      ]),
      _section('Appearance', [
        Segments(
          const ['System', 'Light', 'Dark'],
          selected: Prefs.themeMode.value.index,
          onChanged: (i) {
            final mode = ThemeMode.values[i];
            Prefs.themeMode.value = mode;
            p.setString('theme', mode.name);
          },
        ),
      ]),
      _section('Claude API key', [
        TextField(
          controller: apiKey,
          obscureText: true,
          decoration: const InputDecoration(hintText: 'sk-ant-...', helperText: 'Optional. Needed for photo, voice and daily insights.'),
        ),
      ]),
      FilledButton(onPressed: _save, child: const Text('Save')),
      const SizedBox(height: 24),
      Text(
        'Food data: USDA FoodData Central, Indian Nutrient Databank and Indian Food Composition Tables 2017 (NIN). Contains data from Open Food Facts (world.openfoodfacts.org), available under the Open Database License. Values are estimates.',
        style: context.type.bodySmall,
      ),
    ],
  );
}
