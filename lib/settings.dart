import 'package:flutter/material.dart';

import 'db.dart';

const _activity = {'Sedentary': 1.2, 'Light': 1.375, 'Moderate': 1.55, 'Very active': 1.725};
const _goal = {'Lose': -500, 'Maintain': 0, 'Gain': 300};

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final p = Prefs.p;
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
    decoration: InputDecoration(labelText: label),
    items: [for (final o in options) DropdownMenuItem(value: o, child: Text(o))],
    onChanged: (v) => setState(() => onChanged(v!)),
  );

  Widget _section(String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          ...children,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      _section('About you', [
        Row(
          children: [
            _field(height, 'Height', 'cm'),
            const SizedBox(width: 12),
            _field(weight, 'Weight', 'kg'),
            const SizedBox(width: 12),
            _field(age, 'Age', 'yrs'),
          ],
        ),
        const SizedBox(height: 16),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'Male', label: Text('Male')),
            ButtonSegment(value: 'Female', label: Text('Female')),
          ],
          selected: {sex},
          onSelectionChanged: (s) => setState(() => sex = s.first),
        ),
        _choice('Activity', _activity.keys, activity, (v) => activity = v),
        _choice('Goal', _goal.keys, goal, (v) => goal = v),
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: _calculate, icon: const Icon(Icons.calculate_outlined), label: const Text('Calculate my goals')),
      ]),
      _section('Daily goals', [
        Row(children: [_field(kcal, 'Calories', 'kcal'), const SizedBox(width: 12), _field(protein, 'Protein', 'g')]),
      ]),
      _section('Appearance', [
        const SizedBox(height: 12),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('System')),
            ButtonSegment(value: ThemeMode.light, label: Text('Light')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
          ],
          selected: {Prefs.themeMode.value},
          onSelectionChanged: (s) {
            Prefs.themeMode.value = s.first;
            p.setString('theme', s.first.name);
          },
        ),
      ]),
      _section('Claude API key', [
        TextField(
          controller: apiKey,
          obscureText: true,
          decoration: const InputDecoration(hintText: 'sk-ant-...', helperText: 'Optional · needed for photo, voice and daily insights'),
        ),
      ]),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}
