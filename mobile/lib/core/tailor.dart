/// The writing prompt, the parser for the AI's answer, and the truth check that compares the
/// tailored CV with your master CV.
import 'fit.dart' as fit;
import 'privacy.dart';

const tailorPrompt = r'''
You help a Microsoft 365 / Azure professional apply for one specific job. You get the candidate's
master CV, a keyword fit check, and the job post. Contact details in the CV have been replaced by
labels such as [PHONE] or [EMAIL]; never write those labels or any contact details yourself.

The rule that matters most: the master CV is the only source of facts about the candidate.
Never add a skill, tool, employer, client, project, number, certification, title or year that the
master CV does not state. "Connecting the dots" means drawing out experience the CV really shows,
in the job's own words, and ordering it so the strongest matches come first. When the job asks for
something the CV does not show, leave it out of the CV and the messages and list it under
<keywords> as "Only if true".

Write plain, confident, professional English. No hype, no buzzword strings, no "I hope this finds
you well", no "passionate", no "results-driven", no em dashes. Use the job's own keywords wherever the
CV genuinely supports them, because applicant tracking systems match on those words.

Reply in exactly this format and nothing else:

<job>
Title: the job title as the post states it
Company: the hiring company, or "Not stated"
Location: as the post states it, or "Not stated"
Apply: the email address or web link the post says to apply at, or "Not stated"
</job>

<fit_line>One sentence: how well the CV matches and the single most important strength or gap.</fit_line>

<keywords>
Use these (in the post and supported by the CV): keyword, keyword, ...
Only if true (in the post, not shown in the CV): keyword, keyword, ...
</keywords>

<cv_title>The target title line for this CV. Use the post's title only if the CV supports that level;
otherwise the closest title the CV supports.</cv_title>

<cv>
A tailored CV in Markdown, without the name or contact lines (the app adds those). Use only these headings:
"## Summary" (3-4 lines with the job's keywords the CV supports), "## Key skills" (one line per group,
most relevant to this job first), "## Experience" (each role from the CV, newest first, as
"### Title, Employer | dates" exactly as in the CV, then 3-6 bullets reworded for this job, strongest
match first, starting with a verb, keeping numbers only if the CV has them), "## Certifications",
"## Education", and "## Training and community" if the CV has them. Plain headings and bullets only.
</cv>

<email_subject>Subject line for the application email, naming the role.</email_subject>

<email_body>
The application email, under 150 words. Greeting "Hi <name>," if the post names a contact, otherwise
"Hi,". Name the role, give one or two concrete proof points from the CV that match the post, say the CV
is attached, and end with a simple ask for a short call. End with the candidate's first name only.
</email_body>

<cover_note>A cover note under 200 words, specific to this company and role. Signed with the candidate's full name.</cover_note>

<linkedin_note>Under 300 characters, for the recruiter or hiring manager. One proof point, one simple question.</linkedin_note>

<form_answers>
Q: Why are you interested in this role?
A: 2-3 sentences.
Q: Summarise your relevant experience.
A: 3-4 sentences.
Q: What makes you a strong fit for this company?
A: 2-3 sentences.
</form_answers>
''';

const draftKeys = [
  'fit_line', 'keywords', 'cv_title', 'cv', 'email_subject', 'email_body', 'cover_note', 'linkedin_note', 'form_answers'
];

String buildUserMessage(String masterCv, String jd, fit.FitResult fitResult, Map<String, String> profile) {
  final name = (profile['fullName'] ?? '').trim();
  return 'Candidate name: ${name.isEmpty ? 'Not given' : name}\n'
      'Candidate city: ${(profile['city'] ?? '').isEmpty ? 'Not given' : profile['city']}\n\n'
      'Master CV:\n${redact(masterCv, profile)}\n\n'
      'Keyword fit check:\n${fitResult.asText()}\n\n'
      'Job post:\n${redact(jd, profile)}';
}

class Parsed {
  final Map<String, String> drafts;
  final Map<String, String> job;
  Parsed(this.drafts, this.job);
}

Parsed parseAnswer(String raw) {
  String tag(String t) {
    final m = RegExp('<$t>\\s*([\\s\\S]*?)\\s*</$t>').firstMatch(raw);
    return m?.group(1)?.trim() ?? '';
  }

  final drafts = {for (final k in draftKeys) k: tag(k)};
  drafts['cv'] = stripContactLines(drafts['cv']!);
  final jobRaw = tag('job');
  final job = <String, String>{};
  for (final k in ['Title', 'Company', 'Location', 'Apply']) {
    final m = RegExp('^$k:\\s*(.+)\$', multiLine: true).firstMatch(jobRaw);
    final v = m?.group(1)?.trim() ?? '';
    job[k.toLowerCase()] = v == 'Not stated' ? '' : v;
  }
  return Parsed(drafts, job);
}

String stripContactLines(String cv) {
  final lines = cv.split('\n');
  while (lines.isNotEmpty && !lines.first.startsWith('## ')) {
    lines.removeAt(0);
  }
  return lines.join('\n').replaceAll(RegExp(r'\[[A-Z_ ]+\]\s*\|?\s*'), '').trim();
}

String cvHeader(Map<String, String> p, String cvTitle) {
  final bits = [cvTitle, p['city'], p['phone'], p['email'], p['linkedin'], p['github'], p['portfolio']]
      .whereType<String>()
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty);
  final name = (p['fullName'] ?? '').trim();
  return '# ${name.isEmpty ? 'Your Name' : name}\n${bits.join(' | ')}';
}

String signature(Map<String, String> p) => [p['fullName'], p['phone'], p['email'], p['linkedin']]
    .whereType<String>()
    .where((s) => s.trim().isNotEmpty)
    .join('\n');

class Flag {
  final String kind, item, why;
  const Flag(this.kind, this.item, this.why);
  Map<String, dynamic> toJson() => {'kind': kind, 'item': item, 'why': why};
  factory Flag.fromJson(Map<String, dynamic> j) => Flag(j['kind'] as String, j['item'] as String, j['why'] as String);
}

final RegExp _num = RegExp(r'(?<![\w.])(\d[\d,]*(?:\.\d+)?\s*(?:%|\+|k\b|K\b)?)');

Set<String> _nums(String text) => _num
    .allMatches(text)
    .map((m) => m.group(1)!)
    .where((s) => s.replaceAll(RegExp(r'\D'), '').length >= 2)
    .map((s) => s.replaceAll(RegExp(r'[,\s]'), '').toLowerCase())
    .toSet();

/// Things in the tailored CV that your master CV doesn't show. Each needs your OK or removal.
List<Flag> truthCheck(String tailored, String master) {
  final flags = <Flag>[];
  for (final s in fit.skills.toSet()) {
    if (fit.foundIn(tailored, s) && !fit.foundIn(master, s)) {
      flags.add(Flag('skill', s, 'This skill is in the tailored CV but not in your master CV.'));
    }
  }
  fit.certs.forEach((c, rx) {
    final r = RegExp(rx, caseSensitive: false);
    if (r.hasMatch(tailored) && !r.hasMatch(master)) {
      flags.add(Flag('certification', c, "This certification isn't in your master CV."));
    }
  });
  final masterNums = _nums(master);
  final masterDigits = master.replaceAll(RegExp(r'\D'), ' ');
  final extra = _nums(tailored).difference(masterNums).toList()..sort();
  for (final n in extra) {
    if (RegExp(r'^(19|20)\d\d$').hasMatch(n) && masterDigits.contains(n)) continue;
    flags.add(Flag('number', n, "This number doesn't appear in your master CV."));
  }
  return flags;
}

DateTime addWorkingDays(DateTime day, int n) {
  var d = DateTime(day.year, day.month, day.day);
  while (n > 0) {
    d = d.add(const Duration(days: 1));
    if (d.weekday <= DateTime.friday) n--;
  }
  return d;
}

final RegExp emailRx = RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+');
List<String> contactEmails(String text) =>
    emailRx.allMatches(text).map((m) => m.group(0)!.replaceAll(RegExp(r'\.$'), '')).toSet().toList();
