import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'about.dart';
import 'db.dart';
import 'health_sync.dart';
import 'main.dart';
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
  late final fibre = TextEditingController(text: Prefs.fibreGoal.round().toString());
  late final keys = {for (final a in AiProvider.values) a: TextEditingController(text: p.getString(a.prefKey))};
  late AiProvider provider = Prefs.provider;
  late String sex = p.getString('sex') ?? 'Male';
  late String activity = p.getString('activity') ?? 'Light';
  late String goal = p.getString('goal') ?? 'Maintain';

  @override
  void initState() {
    super.initState();
    HealthSync.verifyAccess().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _toggleHealthSync(bool on) async {
    if (!on) {
      await HealthSync.disable();
    } else {
      App.keepPlace = true;
      final problem = await HealthSync.enable().whenComplete(() => App.keepPlace = false);
      if (problem != null && mounted) showToast(context, problem);
    }
    if (mounted) setState(() {});
  }

  Future<void> _export() async {
    App.keepPlace = true;
    try {
      final saved = await FilePicker.saveFile(
        fileName: 'foodiepal-backup-${dayKey(DateTime.now())}.json',
        bytes: utf8.encode(await Db.exportJson()),
        mimeType: 'application/json',
      );
      if (saved != null && mounted) showToast(context, 'Data exported');
    } catch (_) {
      if (mounted) showToast(context, 'Could not export your data');
    } finally {
      App.keepPlace = false;
    }
  }

  Future<void> _import() async {
    App.keepPlace = true;
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['json']);
    App.keepPlace = false;
    if (picked.isEmpty || !mounted) return;
    final replace = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Replace your data?'),
        content: const Text('Your meals, saved foods, favorites and profile on this phone will be replaced with this backup.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Replace')),
        ],
      ),
    );
    if (replace != true || !mounted) return;
    try {
      await Db.importJson(await picked.single.xFile.readAsString());
      if (mounted) Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const Home()), (_) => false);
    } catch (_) {
      if (mounted) showToast(context, "That file isn't a FoodiePal backup");
    }
  }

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
      fibre.text = (double.parse(kcal.text) * 14 / 1000).round().toString();
    });
    _save();
    _saveFibre();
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
    p.setString('aiProvider', provider.name);
    keys.forEach((a, c) => p.setString(a.prefKey, c.text.trim()));
    final k = double.tryParse(kcal.text), pr = double.tryParse(protein.text);
    if (k != null && k > 0) p.setDouble('kcalGoal', k);
    if (pr != null && pr > 0) p.setDouble('proteinGoal', pr);
  }

  // Kept apart from the rest so that, until it is edited, the goal follows the calorie goal.
  void _saveFibre() {
    final f = double.tryParse(fibre.text);
    if (f != null && f > 0) p.setDouble('fibreGoal', f);
  }

  Widget _field(TextEditingController c, String label, String suffix, {VoidCallback? onChanged}) => Expanded(
    child: TextField(
      controller: c,
      keyboardType: TextInputType.number,
      onChanged: (_) => onChanged == null ? _save() : onChanged(),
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
        Row(children: [_field(fibre, 'Fibre', 'g', onChanged: _saveFibre), const Spacer()]),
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
      _section('AI provider', [
        Segments(
          [for (final a in AiProvider.values) a.label],
          selected: provider.index,
          onChanged: (i) {
            setState(() => provider = AiProvider.values[i]);
            _save();
          },
        ),
        TextField(
          key: ValueKey(provider),
          controller: keys[provider],
          onChanged: (_) => _save(),
          obscureText: true,
          decoration: InputDecoration(
            labelText: '${provider.label} API key',
            hintText: provider.hint,
            helperText: provider.vision
                ? 'Optional. Needed for photo logging and daily insights. Get one at ${provider.site}.'
                : "Optional. Needed for daily insights. ${provider.label} can't read photos, so photo logging needs Claude or Gemini. Get a key at ${provider.site}.",
            helperMaxLines: 3,
          ),
        ),
      ]),
      if (Platform.isAndroid || Platform.isIOS)
        _section(Platform.isIOS ? 'Apple Health' : 'Health Connect', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Sync meals', style: context.type.titleMedium),
            subtitle: Text(
              'Sends your meals and nutrition, including fibre, to ${Platform.isIOS ? 'Apple Health' : 'Health Connect'}${Platform.isIOS ? ' when you open or leave the app' : ' in the background'}.',
              style: context.type.labelMedium,
            ),
            inactiveThumbColor: context.c.muted,
            value: HealthSync.enabled,
            onChanged: _toggleHealthSync,
          ),
        ]),
      _section('Your data', [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(onPressed: _export, icon: const Icon(Icons.upload_outlined, size: 18), label: const Text('Export')),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(onPressed: _import, icon: const Icon(Icons.download_outlined, size: 18), label: const Text('Import')),
            ),
          ],
        ),
        Text('A JSON backup of your meals, saved foods, favorites and profile. Your API keys are not included.', style: context.type.labelMedium),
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
