import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'db.dart';
import 'ui.dart';

/// Lets the user adjust grams or drop items estimated by Claude before saving.
class ReviewScreen extends StatefulWidget {
  final List<Entry> items;
  const ReviewScreen({super.key, required this.items});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final items = [...widget.items];
  late final grams = {for (final e in items) e: e.grams};

  Entry _current(Entry e) => e.scaled(grams[e]!);

  @override
  Widget build(BuildContext context) {
    final list = items.map(_current).toList();
    final t = Entry.total('', list);
    return Scaffold(
      appBar: AppBar(title: const Text('Review')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Text('Check the portions before they go in your diary.', style: context.type.bodyLarge),
          const SizedBox(height: 16),
          Divider(color: context.c.border),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text('No food detected', textAlign: TextAlign.center, style: context.type.bodyLarge),
            ),
          for (final e in items) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.name, style: context.type.titleMedium),
                        const SizedBox(height: 4),
                        MetaLine(['${_current(e).kcal.round()} kcal', ..._current(e).macros]),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 84,
                    child: TextFormField(
                      initialValue: e.grams.round().toString(),
                      keyboardType: TextInputType.number,
                      style: context.type.bodyLarge?.copyWith(fontFeatures: tabular),
                      decoration: const InputDecoration(suffixText: 'g', isDense: true),
                      onChanged: (v) => setState(() => grams[e] = double.tryParse(v) ?? 0),
                    ),
                  ),
                  IconButton(onPressed: () => setState(() => items.remove(e)), tooltip: 'Remove', icon: const Icon(Icons.close)),
                ],
              ),
            ),
            const Divider(),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton(onPressed: items.isEmpty ? null : () => Navigator.pop(context, list), child: Text('Add ${t.kcal.round()} kcal')),
        ),
      ),
    );
  }
}

/// Change a logged item's portion or meal, or remove it.
class EditEntrySheet extends StatefulWidget {
  final Entry entry;
  final VoidCallback onRemove;
  const EditEntrySheet({super.key, required this.entry, required this.onRemove});

  @override
  State<EditEntrySheet> createState() => _EditEntrySheetState();
}

class _EditEntrySheetState extends State<EditEntrySheet> {
  late final grams = TextEditingController(text: widget.entry.grams.round().toString());
  late String meal = widget.entry.meal;

  // An item logged without a weight can't be rescaled, so its values stay as they are.
  Entry get updated {
    final e = widget.entry;
    return Entry.fromMap({...(e.grams > 0 ? e.scaled(double.tryParse(grams.text) ?? 0) : e).toMap(), 'meal': meal});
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
          const SizedBox(height: 20),
          TextField(
            controller: grams,
            enabled: widget.entry.grams > 0,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Portion', suffixText: 'g'),
            onChanged: (_) => setState(() {}),
          ),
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
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final m in meals) ChoiceChip(label: Text(m), selected: meal == m, onSelected: (_) => setState(() => meal = m))],
          ),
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

class VoiceDialog extends StatefulWidget {
  const VoiceDialog({super.key});

  @override
  State<VoiceDialog> createState() => _VoiceDialogState();
}

class _VoiceDialogState extends State<VoiceDialog> {
  final speech = SpeechToText();
  final text = TextEditingController();
  bool listening = false;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void dispose() {
    speech.stop();
    text.dispose();
    super.dispose();
  }

  Future<void> _listen() async {
    if (!await speech.initialize(onStatus: (s) => mounted ? setState(() => listening = s == 'listening') : null)) return;
    await speech.listen(
      onResult: (r) => setState(() => text.text = r.recognizedWords),
      listenOptions: SpeechListenOptions(listenMode: ListenMode.dictation, pauseFor: const Duration(seconds: 4)),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('What did you eat?'),
    content: TextField(
      controller: text,
      maxLines: 4,
      minLines: 2,
      decoration: const InputDecoration(hintText: 'e.g. 80 g rice, 1 bowl dal and 2 rotis'),
    ),
    actions: [
      IconButton(
        onPressed: listening ? speech.stop : _listen,
        icon: Icon(listening ? Icons.stop : Icons.mic, color: listening ? context.c.flame : null),
      ),
      FilledButton(onPressed: () => Navigator.pop(context, text.text), child: const Text('Log')),
    ],
  );
}
