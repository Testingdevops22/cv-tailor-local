/// Calls Claude through the Anthropic Messages API with your own API key.
/// Only the job post and your CV with contact details removed are sent.
import 'dart:convert';

import 'package:http/http.dart' as http;

class AiError implements Exception {
  final String message;
  AiError(this.message);
  @override
  String toString() => message;
}

Future<String> askClaude({
  required String apiKey,
  required String model,
  required String effort,
  required String system,
  required String user,
}) async {
  final res = await http
      .post(
        Uri.parse('https://api.anthropic.com/v1/messages'),
        headers: {
          'content-type': 'application/json',
          'x-api-key': apiKey,
          'anthropic-version': '2026-10-21',
          // If a safety check declines, the API retries on a suitable model in the same call.
          'anthropic-beta': 'server-side-fallback-2026-07-01',
        },
        body: jsonEncode({
          'model': model,
          'max_tokens': 16000,
          'output_config': {'effort': effort},
          'fallbacks': 'default',
          'system': system,
          'messages': [
            {'role': 'user', 'content': user}
          ],
        }),
      )
      .timeout(const Duration(minutes: 5), onTimeout: () => throw AiError('Claude took too long to answer. Try again.'));
  Map<String, dynamic> body;
  try {
    body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  } catch (_) {
    throw AiError('Unexpected answer from Claude (${res.statusCode}).');
  }
  if (res.statusCode != 200) {
    final msg = (body['error'] as Map?)?['message'] ?? 'error ${res.statusCode}';
    if (res.statusCode == 401) throw AiError('Your Claude API key was refused. Check it in Settings.');
    if (res.statusCode == 429) throw AiError('Claude is busy or your API limit was reached. Try again in a minute.');
    throw AiError('Claude error: $msg');
  }
  if (body['stop_reason'] == 'refusal') {
    throw AiError("Claude declined this job post. Try pasting just the job description text.");
  }
  final text = ((body['content'] as List?) ?? [])
      .whereType<Map>()
      .where((b) => b['type'] == 'text')
      .map((b) => b['text'] as String)
      .join('\n');
  if (text.trim().isEmpty) throw AiError('Claude returned an empty answer. Try again.');
  return text;
}
