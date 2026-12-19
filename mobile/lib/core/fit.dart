/// How well your CV covers a job post, by keyword. Must-have skills count double.
/// This only compares words; it never decides what you know.
import 'synonyms.dart';
import 'years.dart';

const List<String> skills = [
  'microsoft 365', 'exchange online', 'exchange server', 'hybrid exchange', 'sharepoint', 'onedrive', 'teams', 'teams voice',
  'intune', 'autopilot', 'sccm', 'co-management', 'windows 11', 'windows 10', 'wufb', 'patch management', 'entra id',
  'conditional access', 'mfa', 'pim', 'entra connect', 'active directory', 'group policy', 'azure', 'azure virtual desktop',
  'windows 365', 'defender', 'purview', 'dlp', 'sensitivity labels', 'retention', 'ediscovery', 'sentinel', 'powershell',
  'graph', 'power platform', 'power automate', 'power apps', 'copilot', 'cross-tenant migration', 'quest', 'sharegate',
  'bittitan', 'spmt', 'migration', 'mail flow', 'dns', 'spf', 'dkim', 'dmarc', 'itil', 'servicenow', 'jira', 'qualys', 'tenable',
  'vmware', 'citrix', 'linux', 'networking', 'terraform', 'bicep', 'arm templates', 'devops', 'zero trust', 'sso', 'saml',
  'oauth', 'scim', 'jamf', 'ios', 'android enterprise', 'macos', 'm365 copilot', 'governance', 'licensing', 'team leadership',
  'client-facing', 'training', 'documentation', 'solution design', 'pre-sales',
];

const Map<String, List<String>> extraNames = {
  'hybrid exchange': ['exchange hybrid', 'hybrid configuration'],
  'teams voice': ['teams phone', 'direct routing', 'operator connect', 'calling plans'],
  'co-management': ['comanagement', 'co management'],
  'wufb': ['windows update for business', 'update rings', 'wufb'],
  'patch management': ['patching', 'patch management', 'windows updates'],
  'pim': ['privileged identity management', 'pim'],
  'entra connect': ['azure ad connect', 'aad connect', 'entra connect', 'cloud sync'],
  'group policy': ['gpo', 'group policy'],
  'sensitivity labels': ['sensitivity label', 'aip', 'information protection'],
  'retention': ['retention policies', 'retention labels', 'retention'],
  'ediscovery': ['ediscovery', 'e-discovery', 'litigation hold'],
  'mail flow': ['mail flow', 'transport rules', 'connectors'],
  'team leadership': ['lead a team', 'leading a team', 'team lead', 'led a team', 'mentor', 'people management', 'lead engineer'],
  'client-facing': ['client-facing', 'customer-facing', 'stakeholder', 'client facing', 'customer facing'],
  'training': ['training', 'trained', 'knowledge transfer', 'workshops'],
  'solution design': ['solution design', 'architect', 'design and implement', 'hld', 'lld'],
  'pre-sales': ['pre-sales', 'presales', 'rfp', 'proposals'],
  'm365 copilot': ['microsoft 365 copilot', 'm365 copilot', 'copilot for microsoft 365'],
  'zero trust': ['zero trust'],
  'arm templates': ['arm template', 'arm templates'],
  'licensing': ['licensing', 'licences', 'licenses'],
};

const Map<String, String> certs = {
  'MS-102': r'ms-102|ms-100|ms-101|microsoft 365 (certified:? )?administrator',
  'SC-300': r'sc-300|identity and access administrator',
  'MD-102': r'md-102|md-100|md-101|endpoint administrator',
  'AZ-104': r'az-104|azure administrator',
  'AZ-305': r'az-305|azure solutions architect',
  'SC-100': r'sc-100|cybersecurity architect',
  'MS-700': r'ms-700|teams administrator',
  'SC-401': r'sc-401|sc-400|information security administrator',
  'AZ-500': r'az-500|azure security engineer',
  'ITIL': r'\bitil\b',
};

final RegExp _must = RegExp(
    r"\b(must|required|requirements?|responsibilit(?:y|ies)|mandatory|essential|minimum|need to have|you have|you bring|qualifications?|what you.ll need|skills? required|key skills|experience (with|in))\b",
    caseSensitive: false);
final RegExp _nice =
    RegExp(r'\b(nice to have|preferred|desirable|bonus|plus|good to have|advantage|ideally)\b', caseSensitive: false);
final RegExp _other =
    RegExp(r'^(about|who we are|benefits|what we offer|perks|why join)', caseSensitive: false);

List<String> names(String skill) {
  final out = <String>{skill, ...related(skill), ...(extraNames[skill] ?? const [])};
  return out.toList();
}

final Map<String, RegExp> _rxCache = {};
RegExp _rx(String name) => _rxCache.putIfAbsent(
    name, () => RegExp('(?<![a-z0-9])${RegExp.escape(name)}(?![a-z0-9])', caseSensitive: false));

bool foundIn(String text, String skill) => names(skill).any((n) => _rx(n).hasMatch(text));

class SkillHit {
  final String skill;
  final bool covered;
  const SkillHit(this.skill, this.covered);
  Map<String, dynamic> toJson() => {'skill': skill, 'covered': covered};
  factory SkillHit.fromJson(Map<String, dynamic> j) => SkillHit(j['skill'] as String, j['covered'] as bool);
}

class FitResult {
  final int? score;
  final List<SkillHit> must, nice, other, certs;
  final int? yearsAsked, yearsHave;
  const FitResult(this.score, this.must, this.nice, this.other, this.certs, this.yearsAsked, this.yearsHave);

  List<String> get gaps => [...must, ...nice].where((h) => !h.covered).map((h) => h.skill).toList();
  List<String> get covered => [...must, ...nice].where((h) => h.covered).map((h) => h.skill).toList();

  Map<String, dynamic> toJson() => {
        'score': score,
        'must': must.map((e) => e.toJson()).toList(),
        'nice': nice.map((e) => e.toJson()).toList(),
        'other': other.map((e) => e.toJson()).toList(),
        'certs': certs.map((e) => e.toJson()).toList(),
        'yearsAsked': yearsAsked,
        'yearsHave': yearsHave,
      };

  factory FitResult.fromJson(Map<String, dynamic> j) {
    List<SkillHit> l(String k) =>
        ((j[k] as List?) ?? const []).map((e) => SkillHit.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    return FitResult(j['score'] as int?, l('must'), l('nice'), l('other'), l('certs'), j['yearsAsked'] as int?,
        j['yearsHave'] as int?);
  }

  String asText() {
    String fmt(List<SkillHit> xs) =>
        xs.isEmpty ? 'none found' : xs.map((h) => '${h.skill} (${h.covered ? 'in profile' : 'NOT in profile'})').join(', ');
    return 'Score: ${score ?? 'n/a'}%\nMust-haves: ${fmt(must)}\nNice-to-haves: ${fmt(nice)}\nAlso mentioned: ${fmt(other)}\n'
        'Certifications asked: ${fmt(certs)}\nYears asked: $yearsAsked; years in profile: $yearsHave';
  }
}

List<MapEntry<String, String>> _sections(String jd) {
  final parts = jd
      .split(RegExp(r'(?:\n|•|·|;|(?<=[.!?])\s+(?=[A-Z]))'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty);
  var mode = 'other';
  final out = <MapEntry<String, String>>[];
  for (final p in parts) {
    if (_nice.hasMatch(p)) {
      mode = 'nice';
    } else if (_must.hasMatch(p)) {
      mode = 'must';
    } else if (_other.hasMatch(p)) {
      mode = 'other';
    }
    out.add(MapEntry(mode, p));
  }
  return out;
}

FitResult score(String jd, String profile) {
  final tagged = _sections(jd);
  var asked = <String, String>{};
  for (final skill in skills.toSet()) {
    final where = tagged.where((e) => foundIn(e.value, skill)).map((e) => e.key).toList();
    if (where.isNotEmpty) {
      asked[skill] = where.contains('must') ? 'must' : (where.contains('nice') ? 'nice' : 'other');
    }
  }
  if (asked.isNotEmpty && !asked.values.contains('must')) {
    asked = asked.map((k, v) => MapEntry(k, v == 'nice' ? 'nice' : 'must'));
  }
  List<SkillHit> group(String g) =>
      asked.entries.where((e) => e.value == g).map((e) => SkillHit(e.key, foundIn(profile, e.key))).toList();
  final must = group('must'), nice = group('nice'), other = group('other');
  final total = 2 * must.length + nice.length + other.length;
  final have = 2 * must.where((h) => h.covered).length +
      nice.where((h) => h.covered).length +
      other.where((h) => h.covered).length;
  final certHits = <SkillHit>[];
  certs.forEach((c, rx) {
    final r = RegExp(rx, caseSensitive: false);
    if (r.hasMatch(jd)) certHits.add(SkillHit(c, r.hasMatch(profile)));
  });
  final yrs = RegExp(r'(\d{1,2})\+?\s*(?:years|yrs)', caseSensitive: false)
      .allMatches(profile)
      .map((m) => int.parse(m.group(1)!))
      .toList();
  return FitResult(
    total == 0 ? null : (100 * have / total).round(),
    must,
    nice,
    other,
    certHits,
    yearsRequired('', jd),
    yrs.isEmpty ? null : yrs.reduce((a, b) => a > b ? a : b),
  );
}
