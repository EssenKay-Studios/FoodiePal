import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'claude.dart';
import 'db.dart';
import 'review.dart';
import 'ui.dart';

List<Map<String, dynamic>>? _foods;

// Hand-picked staples first, then Indian dishes and ingredients, then USDA, then packaged products.
List<Map<String, dynamic>> _parseFoods(List<String> files) {
  final seen = <String>{};
  return [
    for (final (tier, file) in files.indexed)
      for (final f in jsonDecode(file) as List)
        if (seen.add((f['n'] as String).toLowerCase()))
          {...f as Map<String, dynamic>, 'tier': tier, 'key': ' ${'${f['n']} ${f['a'] ?? ''}'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ')} '},
  ];
}

List<Map<String, dynamic>> _search(List<Map<String, dynamic>> foods, String query) {
  final tokens = query.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((t) => t.isNotEmpty).toList();
  if (tokens.isEmpty) return [];
  int rank(Map<String, dynamic> f) => (f['key'] as String).startsWith(' ${tokens.join(' ')}')
      ? 0
      : tokens.every((t) => (f['key'] as String).contains(' $t '))
      ? 1
      : 2;
  final found = foods.where((f) => tokens.every((t) => (f['key'] as String).contains(' $t'))).toList();
  int compare(Map<String, dynamic> a, Map<String, dynamic> b) {
    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    final byTier = (a['tier'] as int).compareTo(b['tier'] as int);
    return byTier != 0 ? byTier : (a['n'] as String).length.compareTo((b['n'] as String).length);
  }

  return found..sort(compare);
}

String _trim(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

/// Default portion for a food: its first listed serving, or 100 g.
(String, num) _portion(Map<String, dynamic> f) {
  final s = f['s'] as Map;
  return s.isEmpty ? ('g', 100) : (s.keys.first as String, s.values.first as num);
}

String _portionText(String label, num grams) => switch (label) {
  'g' || 'your portion' => '${grams.round()} g',
  'typical serving' => 'Typical serving (${grams.round()} g)',
  _ => '1 $label (${_trim(grams < 10 ? grams : grams.round())} g)',
};

Entry _entry(Map<String, dynamic> f, String meal, num grams) => Entry(
  date: dayKey(selectedDay.value),
  meal: meal,
  name: f['n'],
  grams: 100,
  kcal: (f['k'] as num).toDouble(),
  protein: (f['p'] as num).toDouble(),
  carbs: (f['c'] as num).toDouble(),
  fat: (f['f'] as num).toDouble(),
).scaled(grams.toDouble());

/// Photo, voice and insights need a Claude API key; asks for one if missing.
Future<bool> ensureClaudeKey(BuildContext context) async {
  if (Prefs.apiKey.isNotEmpty) return true;
  final key = TextEditingController();
  final saved = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Set up Claude API key'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Photo, voice logging and daily insights use Claude. Paste your API key from console.anthropic.com. You can change it later in Profile.'),
          const SizedBox(height: 12),
          TextField(
            controller: key,
            obscureText: true,
            decoration: const InputDecoration(hintText: 'sk-ant-...'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Not now')),
        TextButton(onPressed: () => Navigator.pop(c, key.text.trim().isNotEmpty), child: const Text('Save')),
      ],
    ),
  );
  if (saved == true) await Prefs.p.setString('apiKey', key.text.trim());
  return saved == true;
}

class LogMealScreen extends StatefulWidget {
  final String meal;
  const LogMealScreen({super.key, required this.meal});

  @override
  State<LogMealScreen> createState() => _LogMealScreenState();
}

class _LogMealScreenState extends State<LogMealScreen> with DiaryData {
  late String meal = widget.meal;
  String query = '';
  List<Entry> recent = [];
  List<SavedFood> saved = [];

  @override
  void initState() {
    super.initState();
    if (_foods == null) {
      Future.wait(
        ['assets/foods.json', 'assets/foods_indb.json', 'assets/foods_ifct.json', 'assets/foods_usda.json', 'assets/foods_off.json'].map(rootBundle.loadString),
      ).then((files) => compute(_parseFoods, files)).then((foods) {
        _foods = foods;
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Future<void> reload() async {
    final r = await Db.recent();
    final s = await Db.savedFoods();
    if (mounted) {
      setState(() {
        recent = r.where((e) => e.grams > 0).toList();
        saved = s;
      });
    }
  }

  void _toast(Object msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$msg')));

  Future<void> _addAll(List<Entry> items) async {
    for (final e in items) {
      await Db.add(e);
    }
    if (mounted && items.isNotEmpty) _toast(items.length == 1 ? 'Added ${items.first.name} to $meal' : 'Added ${items.length} items to $meal');
  }

  Future<void> _detail(Map<String, dynamic> food) async {
    final entry = await Navigator.push<Entry>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodDetailScreen(food: food, meal: meal),
      ),
    );
    if (entry != null) _addAll([entry]);
  }

  List<Entry> _savedItems(SavedFood f) => f.items.map((e) => Entry.fromMap({...e.toMap(), 'date': dayKey(selectedDay.value), 'meal': meal})).toList();

  Future<void> _review(List<Entry> items) async {
    final confirmed = await Navigator.push<List<Entry>>(context, MaterialPageRoute(builder: (_) => ReviewScreen(items: items)));
    if (confirmed != null) _addAll(confirmed);
  }

  Future<void> _estimate(Future<List<Entry>> Function() estimate) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final items = await estimate();
      if (!mounted) return;
      Navigator.pop(context);
      _review(items);
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      _toast(e);
    }
  }

  Future<void> _voice() async {
    if (!await ensureClaudeKey(context) || !mounted) return;
    final text = await showDialog<String>(context: context, builder: (_) => const VoiceDialog());
    if (text != null && text.trim().isNotEmpty) _estimate(() => estimateFoods(dayKey(selectedDay.value), meal, text: text));
  }

  Future<void> _photo() async {
    if (!await ensureClaudeKey(context) || !mounted) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.camera_alt_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(c, ImageSource.camera)),
            ListTile(leading: const Icon(Icons.photo_outlined), title: const Text('Pick a photo'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
          ],
        ),
      ),
    );
    if (source == null) return;
    final img = await ImagePicker().pickImage(source: source, maxWidth: 1280, imageQuality: 80);
    if (img == null) return;
    final bytes = await img.readAsBytes();
    _estimate(() => estimateFoods(dayKey(selectedDay.value), meal, image: bytes));
  }

  Widget _foodRow(Map<String, dynamic> f) {
    final (label, grams) = _portion(f);
    return FoodRow(
      name: f['n'],
      portion: _portionText(label, grams),
      kcal: '${_entry(f, meal, grams).kcal.round()} kcal',
      onTap: () => _detail(f),
      trailing: SquareButton(Icons.add, tooltip: 'Add ${f['n']}', onTap: () => _addAll([_entry(f, meal, grams)])),
    );
  }

  Widget _list(List<Widget> rows, String empty) => rows.isEmpty
      ? Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            empty,
            textAlign: TextAlign.center,
            style: context.type.bodyLarge?.copyWith(color: context.c.muted),
          ),
        )
      : ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          itemCount: rows.length,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (_, i) => rows[i],
        );

  Widget _savedRow(SavedFood f) => Dismissible(
    key: ValueKey(f.id),
    direction: DismissDirection.endToStart,
    background: Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 16),
      child: Icon(Icons.delete_outline, color: context.c.flame),
    ),
    onDismissed: (_) {
      setState(() => saved.remove(f));
      Db.deleteSavedFood(f.id!);
    },
    child: FoodRow(
      name: f.name,
      portion: f.items.length > 1 ? '${f.items.length} items' : '${f.items.first.grams.round()} g',
      kcal: '${Entry.total('', f.items).kcal.round()} kcal',
      onTap: () => _review(_savedItems(f)),
      trailing: SquareButton(Icons.add, tooltip: 'Add ${f.name}', onTap: () => _addAll(_savedItems(f))),
    ),
  );

  Widget _myFoods() {
    final mine = saved.where((f) => f.items.length == 1).map(_savedRow).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: OutlinedButton.icon(
            onPressed: () async {
              final created = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const CreateFoodScreen()));
              if (created == true) reload();
            },
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Create food'),
          ),
        ),
        Expanded(child: _list(mine, 'Foods you create appear here, ready to log again.')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final common = (_foods ?? []).where((f) => f['tier'] == 0).map(_foodRow).toList();
    final results = _search(_foods ?? [], query);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Log a Meal'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Choose meal',
            initialValue: meal,
            onSelected: (m) => setState(() => meal = m),
            itemBuilder: (_) => [for (final m in meals) PopupMenuItem(value: m, child: Text(m))],
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Row(
                children: [
                  Text(
                    meal,
                    style: context.type.labelLarge?.copyWith(color: context.c.green, fontWeight: FontWeight.w600),
                  ),
                  Icon(Icons.keyboard_arrow_down, size: 18, color: context.c.green),
                ],
              ),
            ),
          ),
        ],
      ),
      body: DefaultTabController(
        length: 4,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search for a food (e.g. rice, paneer)',
                        prefixIcon: Icon(Icons.search, size: 20),
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => query = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SquareButton(Icons.mic_none, tooltip: 'Speak what you ate', size: 46, onTap: _voice),
                  const SizedBox(width: 8),
                  SquareButton(Icons.document_scanner_outlined, tooltip: 'Snap a photo of your food', size: 46, onTap: _photo),
                ],
              ),
            ),
            if (query.trim().isNotEmpty)
              Expanded(
                child: _foods == null
                    ? const Center(child: CircularProgressIndicator())
                    : _list(results.take(100).map(_foodRow).toList(), 'No food matches "$query"'),
              )
            else ...[
              const TabBar(
                tabAlignment: TabAlignment.fill,
                tabs: [
                  Tab(text: 'Recent'),
                  Tab(text: 'Common'),
                  Tab(text: 'My Foods'),
                  Tab(text: 'Meals'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _list([
                      for (final e in recent)
                        _foodRow({
                          'n': e.name,
                          'k': e.kcal * 100 / e.grams,
                          'p': e.protein * 100 / e.grams,
                          'c': e.carbs * 100 / e.grams,
                          'f': e.fat * 100 / e.grams,
                          's': {'your portion': e.grams},
                        }),
                    ], 'Foods you log appear here.'),
                    _foods == null ? const Center(child: CircularProgressIndicator()) : _list(common, ''),
                    _myFoods(),
                    _list(saved.where((f) => f.items.length > 1).map(_savedRow).toList(), "Save a meal from Today's Meals to log it again in one tap."),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class FoodDetailScreen extends StatefulWidget {
  final Map<String, dynamic> food;
  final String meal;
  const FoodDetailScreen({super.key, required this.food, required this.meal});

  @override
  State<FoodDetailScreen> createState() => _FoodDetailScreenState();
}

class _FoodDetailScreenState extends State<FoodDetailScreen> {
  late final Map<String, num> units = {...Map<String, num>.from(widget.food['s']), 'g': 1};
  late String unit = units.keys.first;
  late final qty = TextEditingController(text: unit == 'g' ? '100' : '1');

  double get amount => double.tryParse(qty.text) ?? 0;

  void _step(int dir) => setState(() {
    final step = unit == 'g' ? 10 : 0.5;
    final next = amount + dir * step;
    if (next > 0) qty.text = _trim(next);
  });

  Widget _row(String label, double value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: Row(
      children: [
        Expanded(child: Text(label, style: context.type.bodyMedium)),
        Text('${value.round()} g', style: context.type.labelLarge?.copyWith(fontFeatures: tabular)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final e = _entry(widget.food, widget.meal, amount * units[unit]!);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Row(
            children: [
              FoodThumb(e.name, size: 84),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.name, style: context.type.titleLarge),
                    const SizedBox(height: 2),
                    Text('${e.grams.round()} g', style: context.type.labelMedium),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(commas(e.kcal), style: context.type.headlineSmall),
                        const SizedBox(width: 6),
                        Text('kcal', style: context.type.labelMedium),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [_row('Carbs', e.carbs), const Divider(), _row('Protein', e.protein), const Divider(), _row('Fat', e.fat)]),
          ),
          const SizedBox(height: 20),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Serving Size', style: context.type.titleMedium),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final u in units.keys)
                      ChoiceChip(
                        label: Text(u == 'g' ? 'grams' : '$u (${units[u]! < 10 ? units[u] : units[u]!.round()} g)'),
                        selected: unit == u,
                        onSelected: (_) => setState(() {
                          unit = u;
                          qty.text = u == 'g' ? '100' : '1';
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    SquareButton(Icons.remove, tooltip: 'Less', size: 46, onTap: () => _step(-1)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: qty,
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(isDense: true, suffixText: unit == 'g' ? 'g' : null),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SquareButton(Icons.add, tooltip: 'More', size: 46, onTap: () => _step(1)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.of(context).viewInsets.bottom + 12),
          child: FilledButton(onPressed: e.grams > 0 ? () => Navigator.pop(context, e) : null, child: const Text('Add to Diary')),
        ),
      ),
    );
  }
}

class CreateFoodScreen extends StatefulWidget {
  const CreateFoodScreen({super.key});

  @override
  State<CreateFoodScreen> createState() => _CreateFoodScreenState();
}

class _CreateFoodScreenState extends State<CreateFoodScreen> {
  final name = TextEditingController();
  final grams = TextEditingController(text: '100');
  final kcal = TextEditingController();
  final protein = TextEditingController();
  final carbs = TextEditingController();
  final fat = TextEditingController();

  bool get valid => name.text.trim().isNotEmpty && (double.tryParse(grams.text) ?? 0) > 0 && double.tryParse(kcal.text) != null;

  double _num(TextEditingController c) => double.tryParse(c.text) ?? 0;

  Future<void> _save() async {
    final n = name.text.trim();
    await Db.addSavedFood(n, [Entry(date: '', name: n, grams: _num(grams), kcal: _num(kcal), protein: _num(protein), carbs: _num(carbs), fat: _num(fat))]);
    if (mounted) Navigator.pop(context, true);
  }

  Widget _field(TextEditingController c, String label, String suffix) => Expanded(
    child: TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, suffixText: suffix),
      onChanged: (_) => setState(() {}),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create food')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Name'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        Row(children: [_field(grams, 'Portion', 'g'), const SizedBox(width: 12), _field(kcal, 'Calories', 'kcal')]),
        const SizedBox(height: 16),
        Row(
          children: [
            _field(protein, 'Protein', 'g'),
            const SizedBox(width: 12),
            _field(carbs, 'Carbs', 'g'),
            const SizedBox(width: 12),
            _field(fat, 'Fat', 'g'),
          ],
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: valid ? _save : null, child: const Text('Save food')),
      ],
    ),
  );
}
