import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'ai.dart';
import 'db.dart';
import 'main.dart';
import 'review.dart';
import 'ui.dart';

List<Map<String, dynamic>>? _foods;
Future<void>? _loading;

/// Loads the food database once; the splash screen starts this so search is ready straight away.
Future<void> loadFoods() => _loading ??= Future.wait(
  ['assets/foods.json', 'assets/foods_indb.json', 'assets/foods_ifct.json', 'assets/foods_usda.json', 'assets/foods_off.json'].map(rootBundle.loadString),
).then((files) => compute(_parseFoods, files)).then((foods) => _foods = foods);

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

/// Every way to measure a food: [own] servings, those in the food database, and grams.
Map<String, num> servingsFor(String name, [Map? own]) {
  final key = name.toLowerCase();
  final match = _foods?.where((f) => (f['n'] as String).toLowerCase() == key).firstOrNull;
  return {...Map<String, num>.from(own ?? const {}), ...Map<String, num>.from(match?['s'] ?? const {}), 'g': 1};
}

Entry _entry(Map<String, dynamic> f, String meal, num grams) => Entry(
  date: dayKey(selectedDay.value),
  meal: meal,
  name: f['n'],
  grams: 100,
  kcal: (f['k'] as num).toDouble(),
  protein: (f['p'] as num).toDouble(),
  carbs: (f['c'] as num).toDouble(),
  fat: (f['f'] as num).toDouble(),
  fibre: (f['fi'] as num? ?? 0).toDouble(),
).scaled(grams.toDouble());

/// Photo logging and insights need an API key for the chosen AI provider; asks for one if missing.
Future<bool> ensureAiKey(BuildContext context) async {
  if (Prefs.apiKey.isNotEmpty) return true;
  final provider = Prefs.provider;
  final key = TextEditingController();
  final saved = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Set up ${provider.label} API key'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Photo logging and daily insights use ${provider.label}. Paste your API key from ${provider.site}. '
            'You can change it, or pick another provider, later in Profile.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: key,
            obscureText: true,
            decoration: InputDecoration(hintText: provider.hint),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Not now')),
        TextButton(onPressed: () => Navigator.pop(c, key.text.trim().isNotEmpty), child: const Text('Save')),
      ],
    ),
  );
  if (saved == true) await Prefs.p.setString(provider.prefKey, key.text.trim());
  return saved == true;
}

class LogMealScreen extends StatefulWidget {
  final String meal;

  /// Choosing foods for a meal being edited: they're returned instead of logged.
  final bool picking;
  const LogMealScreen({super.key, required this.meal, this.picking = false});

  @override
  State<LogMealScreen> createState() => _LogMealScreenState();
}

class _LogMealScreenState extends State<LogMealScreen> with DiaryData {
  late String meal = widget.meal;
  String query = '';
  List<Entry> recent = [];
  List<SavedFood> saved = [];
  List<Map<String, dynamic>> favorites = [];

  @override
  void initState() {
    super.initState();
    if (_foods == null) {
      loadFoods().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Future<void> reload() async {
    final r = await Db.recent();
    final s = await Db.savedFoods();
    final f = await Db.favorites();
    if (mounted) {
      setState(() {
        recent = r.where((e) => e.grams > 0).toList();
        saved = s;
        favorites = f;
      });
    }
  }

  void _toast(Object msg) => showToast(context, '$msg');

  /// [asMeal] logs the items together under that name.
  Future<void> _addAll(List<Entry> items, {String? asMeal}) async {
    if (widget.picking) {
      Navigator.pop(context, items);
      return;
    }
    final group = '${DateTime.now().microsecondsSinceEpoch}';
    for (final e in items) {
      await Db.add(asMeal == null ? e : Entry.fromMap({...e.toMap(), 'grp': group, 'grp_name': asMeal}));
    }
    if (mounted && items.isNotEmpty) _toast('Added ${asMeal ?? (items.length == 1 ? items.first.name : '${items.length} items')} to $meal');
  }

  Future<void> _detail(Map<String, dynamic> food) async {
    final entry = await Navigator.push<Entry>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodDetailScreen(food: food, meal: meal, action: widget.picking ? 'Add to meal' : 'Add to Diary'),
      ),
    );
    if (entry != null) _addAll([entry]);
  }

  List<Entry> _savedItems(SavedFood f) => f.items.map((e) => Entry.fromMap({...e.toMap(), 'date': dayKey(selectedDay.value), 'meal': meal})).toList();

  Future<void> _review(List<Entry> items, {String? asMeal}) async {
    final confirmed = await Navigator.push<List<Entry>>(
      context,
      MaterialPageRoute(
        builder: (_) => ReviewScreen(items: items, meal: meal),
      ),
    );
    if (confirmed != null) _addAll(confirmed, asMeal: asMeal);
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

  Future<void> _photo() async {
    if (!Prefs.provider.vision) {
      _toast("${Prefs.provider.label} can't read photos. Pick Claude or Gemini in Profile.");
      return;
    }
    if (!await ensureAiKey(context) || !mounted) return;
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
    App.keepPlace = true;
    final img = await ImagePicker().pickImage(source: source, maxWidth: 1280, imageQuality: 80).whenComplete(() => App.keepPlace = false);
    if (img == null) return;
    final bytes = await img.readAsBytes();
    if (!mounted) return;
    final note = await _askNote();
    if (note == null || !mounted) return;
    _estimate(() => estimateFoods(dayKey(selectedDay.value), meal, bytes, note: note));
  }

  /// Lets the person add context the photo can't show. Null means they backed out; empty means no note.
  Future<String?> _askNote() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Anything to add?'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'e.g. tea with no sugar, 130 g rice (weighed)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ''), child: const Text('Skip')),
          TextButton(onPressed: () => Navigator.pop(c, controller.text), child: const Text('Identify')),
        ],
      ),
    );
  }

  Widget _foodRow(Map<String, dynamic> f) {
    final (label, grams) = _portion(f);
    return FoodRow(
      name: f['n'],
      portion: _portionText(label, grams),
      kcal: '${_entry(f, meal, grams).kcal.round()} kcal',
      onTap: () => _detail(f),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FavoriteStar(f),
          SquareButton(Icons.add, color: context.c.green, tooltip: 'Add ${f['n']}', onTap: () => _addAll([_entry(f, meal, grams)])),
        ],
      ),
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

  Widget _savedRow(SavedFood f) => FoodRow(
    name: f.name,
    portion: f.items.length == 1 ? '1 item' : '${f.items.length} items',
    kcal: '${Entry.total('', f.items).kcal.round()} kcal',
    onTap: () => _review(_savedItems(f), asMeal: f.name),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SquareButton(
          Icons.add,
          color: context.c.green,
          tooltip: 'Add ${f.name}',
          onTap: () => _addAll(_savedItems(f), asMeal: f.name),
        ),
        if (!widget.picking)
          PopupMenuButton<void>(
            tooltip: 'More for ${f.name}',
            icon: Icon(Icons.more_vert, color: context.c.muted, size: 20),
            itemBuilder: (_) => [
              PopupMenuItem(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReviewScreen(items: f.items, meal: meal, mealName: f.name, savedId: f.id),
                  ),
                ),
                child: const Text('Edit'),
              ),
              PopupMenuItem(onTap: () => Db.deleteSavedFood(f.id!), child: const Text('Delete')),
            ],
          ),
      ],
    ),
  );

  Widget _withButton(String label, VoidCallback onPressed, Widget list) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: Icon(Icons.add, size: 18, color: context.c.green),
          label: Text(label),
        ),
      ),
      Expanded(child: list),
    ],
  );

  Future<void> _createFood() async {
    final food = await Navigator.push<Entry>(context, MaterialPageRoute(builder: (_) => const FoodFormScreen()));
    if (food != null) Db.addFavorite(food.asFood);
  }

  @override
  Widget build(BuildContext context) {
    final results = _search(_foods ?? [], query);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.picking ? 'Add food' : 'Log a Meal'),
        actions: [
          if (!widget.picking)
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
                      style: context.type.labelLarge?.copyWith(color: context.c.meal(meal), fontWeight: FontWeight.w600),
                    ),
                    Icon(Icons.keyboard_arrow_down, size: 18, color: context.c.meal(meal)),
                  ],
                ),
              ),
            ),
        ],
      ),
      body: DefaultTabController(
        length: 3,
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
                tabs: [
                  Tab(text: 'Favorites'),
                  Tab(text: 'Meals'),
                  Tab(text: 'Recent'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _withButton('Create food', _createFood, _list(favorites.map(_foodRow).toList(), 'Tap the star on any food to keep it here.')),
                    () {
                      final list = _list(saved.map(_savedRow).toList(), 'Create a meal, or save one from the Log tab, to log it in one tap.');
                      return widget.picking
                          ? list
                          : _withButton(
                              'Create meal',
                              () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReviewScreen(items: const [], meal: meal, mealName: ''),
                                ),
                              ),
                              list,
                            );
                    }(),
                    _list([for (final e in recent) _foodRow(e.asFood)], 'Foods you log appear here.'),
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
  final String meal, action;
  const FoodDetailScreen({super.key, required this.food, required this.meal, this.action = 'Add to Diary'});

  @override
  State<FoodDetailScreen> createState() => _FoodDetailScreenState();
}

class _FoodDetailScreenState extends State<FoodDetailScreen> {
  late final units = servingsFor(widget.food['n'], widget.food['s']);
  late double grams = units.keys.first == 'g' ? 100 : units.values.first.toDouble();

  Widget _row(String label, double value, {String? text}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: Row(
      children: [
        Expanded(child: Text(label, style: context.type.bodyMedium)),
        Text('${text ?? value.round()} g', style: context.type.labelLarge?.copyWith(fontFeatures: tabular)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final e = _entry(widget.food, widget.meal, grams);
    return Scaffold(
      appBar: AppBar(actions: [FavoriteStar(widget.food)]),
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
            child: Column(
              children: [
                _row('Carbs', e.carbs),
                const Divider(),
                _row('Protein', e.protein),
                const Divider(),
                _row('Fat', e.fat),
                const Divider(),
                _row('Fibre', e.fibre, text: fibreText(e.fibre)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          AppCard(
            child: ServingPicker(units: units, grams: grams, onChanged: (g) => setState(() => grams = g)),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.of(context).viewInsets.bottom + 12),
          child: FilledButton(onPressed: e.grams > 0 ? () => Navigator.pop(context, e) : null, child: Text(widget.action)),
        ),
      ),
    );
  }
}

/// Chooses a portion in any of a food's servings or grams, starting from the serving that fits [grams].
class ServingPicker extends StatefulWidget {
  final Map<String, num> units;
  final double grams;
  final ValueChanged<double> onChanged;
  const ServingPicker({super.key, required this.units, required this.grams, required this.onChanged});

  @override
  State<ServingPicker> createState() => _ServingPickerState();
}

class _ServingPickerState extends State<ServingPicker> {
  late String unit = widget.units.keys.firstWhere((u) {
    final halves = widget.grams / widget.units[u]! * 2;
    return u != 'g' && halves.round() > 0 && (halves - halves.round()).abs() < 0.01;
  }, orElse: () => 'g');
  late final qty = TextEditingController(text: _trim(double.parse((widget.grams / widget.units[unit]!).toStringAsFixed(1))));

  void _changed() => widget.onChanged((double.tryParse(qty.text) ?? 0) * widget.units[unit]!);

  void _step(int dir) {
    final next = (double.tryParse(qty.text) ?? 0) + dir * (unit == 'g' ? 10 : 0.5);
    if (next <= 0) return;
    setState(() => qty.text = _trim(next));
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final units = widget.units;
    return Column(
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
                onSelected: (_) {
                  setState(() {
                    unit = u;
                    qty.text = u == 'g' ? '100' : '1';
                  });
                  _changed();
                },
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
                onChanged: (_) => _changed(),
              ),
            ),
            const SizedBox(width: 8),
            SquareButton(Icons.add, tooltip: 'More', size: 46, onTap: () => _step(1)),
          ],
        ),
      ],
    );
  }
}

/// Creates a food, or edits one (keeping its date and meal), and returns it.
class FoodFormScreen extends StatefulWidget {
  final Entry? food;
  const FoodFormScreen({super.key, this.food});

  @override
  State<FoodFormScreen> createState() => _FoodFormScreenState();
}

class _FoodFormScreenState extends State<FoodFormScreen> {
  String _text(double? v) => v == null ? '' : _trim(double.parse(v.toStringAsFixed(1)));

  late final name = TextEditingController(text: widget.food?.name);
  late final grams = TextEditingController(text: widget.food == null ? '100' : _text(widget.food!.grams));
  late final kcal = TextEditingController(text: _text(widget.food?.kcal));
  late final protein = TextEditingController(text: _text(widget.food?.protein));
  late final carbs = TextEditingController(text: _text(widget.food?.carbs));
  late final fat = TextEditingController(text: _text(widget.food?.fat));
  late final fibre = TextEditingController(text: _text(widget.food?.fibre));

  bool get valid => name.text.trim().isNotEmpty && (double.tryParse(grams.text) ?? 0) > 0 && double.tryParse(kcal.text) != null;

  double _num(TextEditingController c) => double.tryParse(c.text) ?? 0;

  void _save() => Navigator.pop(
    context,
    Entry(
      date: widget.food?.date ?? '',
      meal: widget.food?.meal ?? '',
      name: name.text.trim(),
      grams: _num(grams),
      kcal: _num(kcal),
      protein: _num(protein),
      carbs: _num(carbs),
      fat: _num(fat),
      fibre: _num(fibre),
    ),
  );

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
    appBar: AppBar(title: Text(widget.food == null ? 'Create food' : 'Edit food')),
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
        const SizedBox(height: 16),
        Row(children: [_field(fibre, 'Fibre', 'g'), const Spacer(flex: 2)]),
        const SizedBox(height: 24),
        FilledButton(onPressed: valid ? _save : null, child: const Text('Save food')),
      ],
    ),
  );
}
