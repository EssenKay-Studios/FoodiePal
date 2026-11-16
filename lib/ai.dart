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
          'fibre': _num,
        },
        'required': ['name', 'grams', 'calories', 'protein', 'carbs', 'fat', 'fibre'],
        'additionalProperties': false,
      },
    },
  },
  'required': ['items'],
  'additionalProperties': false,
};

// "flash-latest" always points at Google's current Flash model, so the app doesn't break when a version is retired.
const _geminiModel = 'gemini-flash-latest';
const _deepseekModel = 'deepseek-chat';

String _failure(http.Response res, Object? body) {
  final error = body is Map ? body['error'] : null;
  final message = error is Map ? error['message'] : (error is String ? error : null);
  return message?.toString() ?? 'Request failed (${res.statusCode})';
}

/// Sends [text] (and a JPEG [image], if given) to the chosen provider. With a [schema] the reply is JSON of that shape.
Future<String> _ask(String text, {Uint8List? image, Map<String, dynamic>? schema}) {
  final provider = Prefs.provider;
  if (image != null && !provider.vision) throw "${provider.label} can't read photos. Pick Claude or Gemini in Profile.";
  return switch (provider) {
    AiProvider.claude => _askClaude(text, image, schema),
    AiProvider.gemini => _askGemini(text, image, schema),
    AiProvider.deepseek => _askDeepseek(text, schema),
  };
}

Future<String> _askClaude(String text, Uint8List? image, Map<String, dynamic>? schema) async {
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
        {
          'role': 'user',
          'content': [
            if (image != null)
              {
                'type': 'image',
                'source': {'type': 'base64', 'media_type': 'image/jpeg', 'data': base64Encode(image)},
              },
            {'type': 'text', 'text': text},
          ],
        },
      ],
    }),
  );
  final body = jsonDecode(utf8.decode(res.bodyBytes));
  if (res.statusCode != 200) throw _failure(res, body);
  if (body['stop_reason'] == 'refusal') throw 'Request was declined';
  return (body['content'] as List).where((b) => b['type'] == 'text').map((b) => b['text']).join().trim();
}

Future<String> _askGemini(String text, Uint8List? image, Map<String, dynamic>? schema) async {
  final res = await http.post(
    Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$_geminiModel:generateContent'),
    headers: {'content-type': 'application/json', 'x-goog-api-key': Prefs.apiKey},
    body: jsonEncode({
      'contents': [
        {
          'role': 'user',
          'parts': [
            if (image != null)
              {
                'inline_data': {'mime_type': 'image/jpeg', 'data': base64Encode(image)},
              },
            {'text': text},
          ],
        },
      ],
      if (schema != null) 'generationConfig': {'responseMimeType': 'application/json', 'responseJsonSchema': schema},
    }),
  );
  final body = jsonDecode(utf8.decode(res.bodyBytes));
  if (res.statusCode != 200) throw _failure(res, body);
  final blocked = body['promptFeedback']?['blockReason'];
  if (blocked != null) throw 'Request was declined';
  final candidates = body['candidates'] as List? ?? const [];
  final parts = candidates.isEmpty ? const [] : (candidates.first['content']?['parts'] as List? ?? const []);
  final out = parts.map((p) => p['text'] ?? '').join().trim();
  if (out.isEmpty) throw 'No answer came back. Try again.';
  return out;
}

Future<String> _askDeepseek(String text, Map<String, dynamic>? schema) async {
  // DeepSeek has a JSON mode but no schema, so the shape goes in the prompt.
  final prompt = schema == null ? text : '$text\n\nReply with only a JSON object that matches this JSON schema:\n${jsonEncode(schema)}';
  final res = await http.post(
    Uri.parse('https://api.deepseek.com/chat/completions'),
    headers: {'content-type': 'application/json', 'authorization': 'Bearer ${Prefs.apiKey}'},
    body: jsonEncode({
      'model': _deepseekModel,
      'max_tokens': 4000,
      'messages': [
        {'role': 'user', 'content': prompt},
      ],
      if (schema != null) 'response_format': {'type': 'json_object'},
    }),
  );
  final body = jsonDecode(utf8.decode(res.bodyBytes));
  if (res.statusCode != 200) throw _failure(res, body);
  final out = (body['choices'] as List?)?.firstOrNull?['message']?['content']?.toString().trim() ?? '';
  if (out.isEmpty) throw 'No answer came back. Try again.';
  return out;
}

double _grams(Object? v) => (v as num?)?.toDouble() ?? 0;

/// [note] is the person's own context for the photo, such as "tea, no sugar" or "130 g rice, weighed".
Future<List<Entry>> estimateFoods(String date, String meal, Uint8List image, {String note = ''}) async {
  final context = note.trim();
  final out = await _ask(
    'Identify every food and drink in this photo, one item each, and give its portion in grams plus calories, protein, carbs, fat and fibre (g) for that portion.\n'
    'Photos make food look bigger than it is, and estimates from them usually run high. Judge portions as an ordinary home-served amount and do not round up: '
    'a cooked-rice serving is typically 100-150 g, a roti about 30-40 g, a cup of tea or coffee about 150-200 ml.\n'
    '${context.isEmpty ? '' : 'The person says: "$context". Treat this as accurate. Use any weight or quantity they give exactly as stated, and reflect anything they say they left out or added (no sugar, extra ghee, and so on) in the calories and macros.'}',
    image: image,
    schema: _itemsSchema,
  );
  return (jsonDecode(out)['items'] as List)
      .map(
        (i) => Entry(
          date: date,
          meal: meal,
          name: i['name'],
          grams: _grams(i['grams']),
          kcal: _grams(i['calories']),
          protein: _grams(i['protein']),
          carbs: _grams(i['carbs']),
          fat: _grams(i['fat']),
          fibre: _grams(i['fibre']),
        ),
      )
      .toList();
}

Future<String> dayVerdict(List<Entry> entries, bool isToday) {
  final t = Entry.total('', entries);
  final log = entries
      .map(
        (e) =>
            '- ${e.name} ${e.grams.round()}g: ${e.kcal.round()} kcal, P ${e.protein.round()}g, C ${e.carbs.round()}g, F ${e.fat.round()}g, fibre ${fibreText(e.fibre)}g',
      )
      .join('\n');
  final now = DateTime.now();
  return _ask(
    'My daily goals: ${Prefs.kcalGoal.round()} kcal, ${Prefs.proteinGoal.round()} g protein and ${Prefs.fibreGoal.round()} g fibre.\n'
    '${isToday ? 'It is now ${now.hour}:${now.minute.toString().padLeft(2, '0')}. Today so far I ate' : 'On this past day I ate'}:\n$log\n'
    'Total: ${t.kcal.round()} kcal, P ${t.protein.round()}g, C ${t.carbs.round()}g, F ${t.fat.round()}g, fibre ${fibreText(t.fibre)}g.\n'
    'Give a short verdict on the day (2-3 sentences), then 2-3 concrete suggestions '
    '${isToday ? 'for the rest of today' : 'for next time'}. Plain text, no markdown.',
  );
}
