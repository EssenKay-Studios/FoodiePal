import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'add_food.dart';
import 'claude.dart';
import 'db.dart';
import 'review.dart';

const meals = ['Breakfast', 'Lunch', 'Dinner', 'Snacks'];

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  DateTime day = DateTime.now();
  List<Entry> entries = [];
  String? verdict;
  bool loadingVerdict = false;

  String get date => dayKey(day);
  bool get isToday => date == dayKey(DateTime.now());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final e = await Db.day(date);
    setState(() => entries = e);
  }

  void _shiftDay(int d) {
    setState(() {
      day = day.add(Duration(days: d));
      verdict = null;
    });
    _load();
  }

  void _toast(Object msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$msg')));

  // Photo, voice and insights need a Claude API key; ask for one if missing.
  Future<bool> _ensureKey() async {
    if (Prefs.apiKey.isNotEmpty) return true;
    final key = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Set up Claude API key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Photo, voice logging and daily insights use Claude. Paste your API key from console.anthropic.com. You can change it later in Goals.'),
            TextField(
              controller: key,
              obscureText: true,
              decoration: const InputDecoration(hintText: 'sk-ant-...'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(c, key.text.trim().isNotEmpty), child: const Text('Save')),
        ],
      ),
    );
    if (saved == true) await Prefs.p.setString('apiKey', key.text.trim());
    return saved == true;
  }

  Future<void> _aiLog(Future<List<Entry>> Function() estimate) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final items = await estimate();
      if (!mounted) return;
      Navigator.pop(context);
      final confirmed = await Navigator.push<List<Entry>>(context, MaterialPageRoute(builder: (_) => ReviewScreen(items: items)));
      for (final e in confirmed ?? <Entry>[]) {
        await Db.add(e);
      }
      _load();
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      _toast(e);
    }
  }

  Future<void> _photo(String meal, ImageSource source) async {
    if (!await _ensureKey()) return;
    final img = await ImagePicker().pickImage(source: source, maxWidth: 1280, imageQuality: 80);
    if (img == null) return;
    final bytes = await img.readAsBytes();
    _aiLog(() => estimateFoods(date, meal, image: bytes));
  }

  Future<void> _voice(String meal) async {
    if (!await _ensureKey() || !mounted) return;
    final text = await showDialog<String>(context: context, builder: (_) => const VoiceDialog());
    if (text != null && text.trim().isNotEmpty) _aiLog(() => estimateFoods(date, meal, text: text));
  }

  Future<void> _search(String meal) async {
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddFoodScreen(date: date, meal: meal),
      ),
    );
    if (added == true) _load();
  }

  void _addMenu(String meal) => showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Add to $meal', style: Theme.of(context).textTheme.titleMedium),
          for (final (icon, label, action) in [
            (Icons.search, 'Search food', () => _search(meal)),
            (Icons.mic_none, 'Speak what you ate', () => _voice(meal)),
            (Icons.camera_alt_outlined, 'Take a photo', () => _photo(meal, ImageSource.camera)),
            (Icons.photo_outlined, 'Pick a photo', () => _photo(meal, ImageSource.gallery)),
          ])
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              subtitle: icon != Icons.search && Prefs.apiKey.isEmpty ? const Text('Needs Claude API key') : null,
              onTap: () {
                Navigator.pop(c);
                action();
              },
            ),
        ],
      ),
    ),
  );

  Future<void> _getVerdict() async {
    if (!await _ensureKey()) return;
    setState(() => loadingVerdict = true);
    try {
      final v = await dayVerdict(entries, isToday);
      setState(() => verdict = v);
    } catch (e) {
      _toast(e);
    }
    setState(() => loadingVerdict = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Entry.total(date, entries);
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final remaining = Prefs.kcalGoal - t.kcal;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      children: [
        Row(
          children: [
            IconButton(onPressed: () => _shiftDay(-1), icon: const Icon(Icons.chevron_left)),
            Expanded(
              child: Text(isToday ? 'Today' : date, textAlign: TextAlign.center, style: tt.titleMedium),
            ),
            IconButton(onPressed: isToday ? null : () => _shiftDay(1), icon: const Icon(Icons.chevron_right)),
          ],
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Calories', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                Text('Remaining = Goal − Food', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    SizedBox.square(
                      dimension: 120,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: (t.kcal / Prefs.kcalGoal).clamp(0, 1),
                            strokeWidth: 10,
                            strokeCap: StrokeCap.round,
                            backgroundColor: cs.surfaceContainerHighest,
                            color: remaining < 0 ? cs.error : cs.primary,
                          ),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('${remaining.round()}', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                                Text(remaining < 0 ? 'Over' : 'Remaining', style: tt.bodySmall),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(child: Column(children: [_stat(Icons.flag_outlined, 'Goal', Prefs.kcalGoal), _stat(Icons.restaurant, 'Food', t.kcal)])),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    _macro('Protein', t.protein, Prefs.proteinGoal, Colors.teal),
                    _macro('Carbs', t.carbs, null, Colors.orange),
                    _macro('Fat', t.fat, null, Colors.purple),
                  ],
                ),
              ],
            ),
          ),
        ),
        for (final meal in meals) _mealCard(meal, entries.where((e) => e.meal == meal).toList()),
        if (entries.isNotEmpty)
          Card(
            child: ListTile(
              leading: Icon(Icons.auto_awesome, color: cs.primary),
              title: Text(verdict == null ? 'How is my day going?' : 'Daily insight', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: verdict == null ? null : Padding(padding: const EdgeInsets.only(top: 6), child: Text(verdict!)),
              trailing: loadingVerdict ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
              onTap: loadingVerdict ? null : _getVerdict,
            ),
          ),
      ],
    );
  }

  Widget _stat(IconData icon, String label, double value) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, size: 20),
    title: Text(label),
    trailing: Text('${value.round()}', style: const TextStyle(fontWeight: FontWeight.bold)),
  );

  Widget _macro(String label, double value, double? goal, Color color) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: goal == null ? (value > 0 ? 1 : 0) : (value / goal).clamp(0, 1),
            color: color,
            backgroundColor: color.withValues(alpha: 0.15),
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
          ),
          const SizedBox(height: 4),
          Text(goal == null ? '${value.round()} g' : '${value.round()} / ${goal.round()} g', style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    ),
  );

  Widget _mealCard(String meal, List<Entry> items) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(meal, style: const TextStyle(fontWeight: FontWeight.bold)),
            trailing: Text('${Entry.total(date, items).kcal.round()}', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (final e in items) ...[
            const Divider(height: 1, indent: 16),
            Dismissible(
              key: ValueKey(e.id),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 16),
                color: cs.errorContainer,
                child: const Icon(Icons.delete_outline),
              ),
              onDismissed: (_) async {
                await Db.delete(e.id!);
                _load();
              },
              child: ListTile(dense: true, title: Text(e.name), subtitle: Text('${e.grams.round()} g · ${e.macros}'), trailing: Text('${e.kcal.round()}')),
            ),
          ],
          const Divider(height: 1),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _addMenu(meal),
              child: const Text('ADD FOOD', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}
