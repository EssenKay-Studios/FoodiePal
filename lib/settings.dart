import 'package:flutter/material.dart';

import 'about.dart';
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
      showToast(context, 'Enter height, weight and age');
      return;
    }
    final bmr = 10 * w + 6.25 * h - 5 * a + (sex == 'Male' ? 5 : -161);
    setState(() {
      kcal.text = (bmr * _activity[activity]! + _goal[goal]!).round().toString();
      protein.text = (w * 1.6).round().toString();
    });
    _save();
    showToast(context, 'Goals updated');
  }

  // Everything saves as soon as it changes.
  void _save() {
    p.setString('name', name.text.trim());
    p.setString('height', height.text);
    p.setString('weight', weight.text);
    p.setString('age', age.text);
    p.setString('sex', sex);
    p.setString('activity', activity);
    p.setString('goal', goal);
    p.setString('apiKey', apiKey.text.trim());
    final k = double.tryParse(kcal.text), pr = double.tryParse(protein.text);
    if (k != null && k > 0) p.setDouble('kcalGoal', k);
    if (pr != null && pr > 0) p.setDouble('proteinGoal', pr);
  }

  Widget _field(TextEditingController c, String label, String suffix) => Expanded(
    child: TextField(
      controller: c,
      keyboardType: TextInputType.number,
      onChanged: (_) => _save(),
      decoration: InputDecoration(labelText: label, suffixText: suffix),
    ),
  );

  Widget _choice(String label, Iterable<String> options, String value, ValueChanged<String> onChanged) => DropdownButtonFormField<String>(
    initialValue: value,
    style: context.type.bodyLarge?.copyWith(color: context.c.ink),
    decoration: InputDecoration(labelText: label),
    items: [for (final o in options) DropdownMenuItem(value: o, child: Text(o))],
    onChanged: (v) {
      setState(() => onChanged(v!));
      _save();
    },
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
        onTap: () {
          setState(() => goal = g.$1);
          _save();
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(g.$4, color: g.$1 == 'Lose' ? c.flame : (g.$1 == 'Maintain' ? c.green : c.gain), size: 26),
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
          onChanged: (_) => _save(),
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
        Segments(
          const ['Male', 'Female'],
          selected: sex == 'Male' ? 0 : 1,
          onChanged: (i) {
            setState(() => sex = i == 0 ? 'Male' : 'Female');
            _save();
          },
        ),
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
          onChanged: (_) => _save(),
          obscureText: true,
          decoration: const InputDecoration(hintText: 'sk-ant-...', helperText: 'Optional. Needed for photo logging and daily insights.', helperMaxLines: 2),
        ),
      ]),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen())),
        child: Row(
          children: [
            Expanded(child: Text('About', style: context.type.titleMedium)),
            Icon(Icons.chevron_right, color: context.c.muted),
          ],
        ),
      ),
    ],
  );
}
