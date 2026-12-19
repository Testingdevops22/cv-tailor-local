/// Free mode: a small open model (Qwen 3.5 2B, Apache 2.0 licence) runs inside the app.
/// It is downloaded once (about 2.1 GB) and works offline; nothing leaves the phone.
///
/// A phone model has a small memory window, so free mode keeps your CV's real experience
/// exactly as it is: the model writes a new summary and skills line, and the app reorders
/// your own bullet points so the ones matching the job come first.
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import '../core/fit.dart' as fit;
import '../core/assemble.dart';
import '../core/privacy.dart';

final _variant = LiteRtLmModels.qwen3_5_2b.int8;
const localModelName = 'Qwen 3.5 2B';
const localModelSizeGb = '2.1 GB';

bool _initialized = false;

Future<void> initLocalAi() async {
  if (_initialized) return;
  await FlutterEdgeAi.initialize(inferenceEngines: const [LiteRtLmEngine()]);
  _initialized = true;
}

/// Downloads the model the first time (idempotent afterwards) and makes it the active one.
Future<void> ensureLocalModel({void Function(int percent)? onProgress}) async {
  await initLocalAi();
  await FlutterEdgeAi.installModelFromCatalog(_variant).withProgress(onProgress ?? (_) {}).install();
}

Future<String> askLocal(String system, String user, {int maxOutput = 900}) async {
  await ensureLocalModel();
  final model = await FlutterEdgeAi.getActiveModel(defaults: _variant.runtimeDefaults, maxTokens: 4096);
  final chat = await model.openChat(systemInstruction: system, maxOutputTokens: maxOutput);
  try {
    await chat.addQueryChunk(Message.text(text: user, isUser: true));
    final out = StringBuffer();
    await for (final r in chat.generateChatResponseAsync()) {
      if (r is TextResponse) out.write(r.token);
    }
    return out.toString();
  } finally {
    await chat.close();
  }
}

String _tag(String raw, String t) =>
    RegExp('<$t>\\s*([\\s\\S]*?)\\s*</$t>').firstMatch(raw)?.group(1)?.trim() ?? '';

String _clip(String s, int max) => s.length <= max ? s : s.substring(0, max);

const _rules = 'Write plain, professional English. Use only facts in the CV text you are given. '
    'Never add a skill, employer, number, certification or year that is not in it. Never write phone numbers or email addresses.';

/// Returns drafts in the same shape as the Claude path.
Future<Map<String, String>> tailorLocally({
  required String masterCv,
  required String jd,
  required fit.FitResult f,
  required Map<String, String> profile,
  required String jobTitle,
}) async {
  final cv = redact(masterCv, profile);
  final use = f.covered.join(', ');
  final gaps = f.gaps.join(', ');

  final first = await askLocal(
    'You tailor CV summaries for a Microsoft 365 / Azure professional. $_rules',
    'Job post (start):\n${_clip(redact(jd, profile), 1500)}\n\n'
        'Job keywords the CV supports: ${use.isEmpty ? 'none found' : use}\n\n'
        'CV:\n${_clip(cv, 3800)}\n\n'
        'Reply in exactly this format:\n'
        '<job_title>the job title from the post</job_title>\n'
        '<company>the hiring company, or Not stated</company>\n'
        '<cv_title>a title line for this CV that the CV supports</cv_title>\n'
        '<summary>3 sentences for the top of the CV, using the job keywords the CV supports</summary>\n'
        '<skills>one line of the CV\'s own skills, most relevant to this job first, separated by commas</skills>',
    maxOutput: 500,
  );
  final title = _tag(first, 'job_title').isEmpty ? jobTitle : _tag(first, 'job_title');
  final company = _tag(first, 'company');
  final summary = _tag(first, 'summary');
  final name = (profile['fullName'] ?? '').trim();
  final firstName = name.split(' ').first;

  final second = await askLocal(
    'You write short job application messages for ${name.isEmpty ? 'the candidate' : name}. $_rules',
    'Role: $title${company.isEmpty || company == 'Not stated' ? '' : ' at $company'}\n'
        'Candidate summary: $summary\n'
        'Strongest matching skills: ${f.covered.take(5).join(', ')}\n\n'
        'Reply in exactly this format:\n'
        '<email_subject>subject line naming the role</email_subject>\n'
        '<email_body>an application email under 120 words: greeting "Hi,", the role, two proof points from the summary, '
        'the CV is attached, ask for a short call, end with "$firstName"</email_body>\n'
        '<linkedin_note>under 300 characters, one proof point, one question</linkedin_note>\n'
        '<cover_note>under 150 words, signed "$name"</cover_note>\n'
        '<form_answers>Q: Why are you interested in this role?\nA: 2 sentences.\nQ: Summarise your relevant experience.\nA: 3 sentences.</form_answers>',
    maxOutput: 900,
  );

  return {
    'fit_line': f.score == null
        ? 'Free mode: fit based on the job title.'
        : 'Free mode: you cover ${f.covered.length} of ${f.covered.length + f.gaps.length} skills the post names.',
    'keywords': 'Use these: ${use.isEmpty ? '-' : use}\nOnly if true: ${gaps.isEmpty ? '-' : gaps}',
    'cv_title': _tag(first, 'cv_title').isEmpty ? title : _tag(first, 'cv_title'),
    'cv': assembleCv(masterCv, summary, _tag(first, 'skills'), jd, profile),
    'email_subject': _tag(second, 'email_subject').isEmpty ? 'Application: $title' : _tag(second, 'email_subject'),
    'email_body': _tag(second, 'email_body'),
    'cover_note': _tag(second, 'cover_note'),
    'linkedin_note': _tag(second, 'linkedin_note'),
    'form_answers': _tag(second, 'form_answers'),
    '_title': title,
    '_company': company == 'Not stated' ? '' : company,
  };
}

