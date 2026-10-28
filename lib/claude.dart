import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'db.dart';

const _num = {'type': 'number'};
const _itemsSchema = {
  'type': 'object',
  'properties': {
    'items': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
          'grams': _num,
          'calories': _num,
          'protein': _num,
          'carbs': _num,
          'fat': _num,
        },
        'required': ['name', 'grams', 'calories', 'protein', 'carbs', 'fat'],
        'additionalProperties': false,
      },
    },
  },
  'required': ['items'],
  'additionalProperties': false,
};

Future<String> _ask(List<Map<String, dynamic>> content, {Map<String, dynamic>? schema}) async {
  final res = await http.post(
    Uri.parse('https://api.anthropic.com/v1/messages'),
    headers: {
      'content-type': 'application/json',
      'x-api-key': Prefs.apiKey,
      'anthropic-version': '2026-10-21',
      'anthropic-beta': 'server-side-fallback-2026-07-01',
    },
    body: jsonEncode({
      'model': 'claude-opus-5-5',
      'max_tokens': 16000,
      'fallbacks': 'default',
      'output_config': {
        'effort': 'medium',
        if (schema != null) 'format': {'type': 'json_schema', 'schema': schema},
      },
      'messages': [
        {'role': 'user', 'content': content},
      ],
    }),
  );
  final body = jsonDecode(utf8.decode(res.bodyBytes));
  if (res.statusCode != 200) throw body['error']?['message'] ?? 'Request failed (${res.statusCode})';
  if (body['stop_reason'] == 'refusal') throw 'Request was declined';
  return (body['content'] as List).where((b) => b['type'] == 'text').map((b) => b['text']).join().trim();
}

Future<List<Entry>> estimateFoods(String date, String meal, {String? text, Uint8List? image}) async {
  final out = await _ask([
    if (image != null)
      {
        'type': 'image',
        'source': {'type': 'base64', 'media_type': 'image/jpeg', 'data': base64Encode(image)},
      },
    {
      'type': 'text',
      'text': image != null
          ? 'Identify each food in this photo, estimate its portion in grams, and its calories and macros (g) for that portion.'
          : 'I ate: "$text". List each food separately with its weight in grams (convert cups, bowls, katoris, pieces etc. to grams) and its calories and macros (g) for that portion.',
    },
  ], schema: _itemsSchema);
  return (jsonDecode(out)['items'] as List)
      .map(
        (i) => Entry(
          date: date,
          meal: meal,
          name: i['name'],
          grams: (i['grams'] as num).toDouble(),
          kcal: (i['calories'] as num).toDouble(),
          protein: (i['protein'] as num).toDouble(),
          carbs: (i['carbs'] as num).toDouble(),
          fat: (i['fat'] as num).toDouble(),
        ),
      )
      .toList();
}

Future<String> dayVerdict(List<Entry> entries, bool isToday) {
  final t = Entry.total('', entries);
  final log = entries
      .map((e) => '- ${e.name} ${e.grams.round()}g: ${e.kcal.round()} kcal, P ${e.protein.round()}g, C ${e.carbs.round()}g, F ${e.fat.round()}g')
      .join('\n');
  final now = DateTime.now();
  return _ask([
    {
      'type': 'text',
      'text':
          'My daily goals: ${Prefs.kcalGoal.round()} kcal and ${Prefs.proteinGoal.round()} g protein.\n'
          '${isToday ? 'It is now ${now.hour}:${now.minute.toString().padLeft(2, '0')}. Today so far I ate' : 'On this past day I ate'}:\n$log\n'
          'Total: ${t.kcal.round()} kcal, P ${t.protein.round()}g, C ${t.carbs.round()}g, F ${t.fat.round()}g.\n'
          'Give a short verdict on the day (2-3 sentences), then 2-3 concrete suggestions '
          '${isToday ? 'for the rest of today' : 'for next time'}. Plain text, no markdown.',
    },
  ]);
}
