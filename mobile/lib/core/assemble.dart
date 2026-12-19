import 'fit.dart' as fit;
import 'privacy.dart';

/// Builds the CV from your master CV: new Summary and Key skills on top, then your own sections,
/// with each role's bullets reordered so the ones matching the job come first. Nothing is reworded.
String assembleCv(String master, String summary, String skillsLine, String jd, Map<String, String> profile) {
  final asked = fit.skills.where((s) => fit.foundIn(jd, s)).toList();
  int relevance(String line) => asked.where((s) => fit.foundIn(line, s)).length;

  final lines = master.split('\n');
  // Drop the name and contact lines before the first section heading.
  var start = lines.indexWhere((l) => l.startsWith('## '));
  if (start < 0) start = 0;
  final out = <String>['## Summary', summary.isEmpty ? '' : summary];
  if (skillsLine.isNotEmpty) out.addAll(['', '## Key skills', skillsLine]);
  var skip = false;
  final bullets = <String>[];
  void flush() {
    if (bullets.isEmpty) return;
    final indexed = bullets.asMap().entries.toList()
      ..sort((a, b) {
        final r = relevance(b.value).compareTo(relevance(a.value));
        return r != 0 ? r : a.key.compareTo(b.key);
      });
    out.addAll(indexed.map((e) => e.value));
    bullets.clear();
  }

  for (final l in lines.skip(start)) {
    if (l.startsWith('## ')) {
      flush();
      final h = l.toLowerCase();
      skip = h.contains('summary') || h.contains('profile') || h.contains('objective') || h.contains('key skills');
      if (!skip) out.addAll(['', l]);
      continue;
    }
    if (skip) continue;
    if (RegExp(r'^\s*[-*•]\s+').hasMatch(l)) {
      bullets.add(l);
    } else {
      flush();
      if (l.trim().isNotEmpty) out.add(l);
    }
  }
  flush();
  return redactContactOnly(out.join('\n').trim(), profile);
}

/// The CV body never carries contact details; the PDF header adds them.
String redactContactOnly(String text, Map<String, String> profile) =>
    text.split('\n').where((l) => leaks(l, profile).isEmpty).join('\n');
