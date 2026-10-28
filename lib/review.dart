import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'db.dart';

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
        children: [
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('No food detected', textAlign: TextAlign.center),
            ),
          for (final e in items)
            ListTile(
              title: Text(e.name),
              subtitle: Text('${_current(e).kcal.round()} kcal · ${_current(e).macros}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 70,
                    child: TextFormField(
                      initialValue: e.grams.round().toString(),
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(suffixText: 'g', isDense: true),
                      onChanged: (v) => setState(() => grams[e] = double.tryParse(v) ?? 0),
                    ),
                  ),
                  IconButton(onPressed: () => setState(() => items.remove(e)), icon: const Icon(Icons.close)),
                ],
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(onPressed: items.isEmpty ? null : () => Navigator.pop(context, list), child: Text('Add ${t.kcal.round()} kcal')),
        ),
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
        icon: Icon(listening ? Icons.stop : Icons.mic, color: listening ? Colors.red : null),
      ),
      FilledButton(onPressed: () => Navigator.pop(context, text.text), child: const Text('Log')),
    ],
  );
}
