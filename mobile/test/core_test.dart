import 'package:flutter_test/flutter_test.dart';
import 'package:cv_tailor/core/assemble.dart';
import 'package:cv_tailor/core/fit.dart' as fit;
import 'package:cv_tailor/core/privacy.dart';
import 'package:cv_tailor/core/tailor.dart';

const master = '''# Priyanshu Upadhyay
+91 98765 43210 | me@example.com | Noida
## Summary
Microsoft 365 solution architect with 8+ years in cross-tenant migration, Exchange Online, SharePoint and Intune.
## Experience
### Solution Architect, Example Co | 2024 - 2026
- Led cross-tenant migration of 12,000 mailboxes with Quest ODM and SPMT.
- Managed a team of 10 engineers.
## Certifications
MS-102, SC-300, MD-102, AZ-104
''';

const jd = '''Senior Microsoft 365 Migration Consultant
Contoso Ltd, Bengaluru (hybrid). Apply: talent@contoso.example
Requirements: 6+ years Microsoft 365. Must have Exchange Online, SharePoint, cross-tenant migration, Intune, PowerShell.
Nice to have: Purview. MS-102 required.''';

const answer = '''<job>
Title: Senior Microsoft 365 Migration Consultant
Company: Contoso Ltd
Location: Bengaluru
Apply: talent@contoso.example
</job>
<fit_line>Strong match.</fit_line>
<keywords>Only if true: PowerShell</keywords>
<cv_title>Microsoft 365 Migration Architect</cv_title>
<cv>
# Priyanshu Upadhyay
[PHONE] | [EMAIL]
## Summary
Architect with 8+ years in cross-tenant migration across Exchange Online and SharePoint.
## Key skills
Migration: Quest ODM, SPMT; PowerShell
## Experience
### Solution Architect, Example Co | 2024 - 2026
- Led cross-tenant migration of 12,000 mailboxes, cutting downtime by 40%.
</cv>
<email_subject>Application</email_subject>
<email_body>Hi,

Priyanshu</email_body>
<cover_note>c</cover_note>
<linkedin_note>l</linkedin_note>
<form_answers>Q: a
A: b</form_answers>''';

void main() {
  test('fit score finds must-haves, gaps and years', () {
    final r = fit.score(jd, master);
    expect(r.score, isNotNull);
    expect(r.gaps, contains('powershell'));
    expect(r.covered, contains('exchange online'));
    expect(r.yearsAsked, 6);
    expect(r.yearsHave, 8);
    expect(r.certs.first.skill, 'MS-102');
    expect(fit.FitResult.fromJson(r.toJson()).score, r.score);
  });

  test('redaction removes contact details and IDs but keeps years and counts', () {
    final profile = {'phone': '+91 98765 43210', 'dob': '05/09/2002'};
    final out = redact('$master PAN ABCDE1234F Aadhaar 1234 5678 9012 2019-2023 10,000', profile);
    expect(out.contains('98765'), isFalse);
    expect(out.contains('me@example.com'), isFalse);
    expect(out.contains('ABCDE1234F'), isFalse);
    expect(out.contains('1234 5678 9012'), isFalse);
    expect(out.contains('2019-2023'), isTrue);
    expect(out.contains('10,000'), isTrue);
    expect(leaks(buildUserMessage(master, jd, fit.score(jd, master), profile), profile), isEmpty);
  });

  test('parse, strip contact lines, and truth check', () {
    final p = parseAnswer(answer);
    expect(p.job['company'], 'Contoso Ltd');
    expect(p.job['apply'], 'talent@contoso.example');
    expect(p.drafts['cv']!.startsWith('## Summary'), isTrue);
    expect(p.drafts['cv']!.contains('[PHONE]'), isFalse);
    final flags = truthCheck(p.drafts['cv']!, master).map((f) => f.item).toSet();
    expect(flags, contains('powershell'));
    expect(flags, contains('40%'));
    expect(flags.contains('12000'), isFalse);
  });

  test('header, working days, contact emails', () {
    expect(cvHeader({'fullName': 'P U', 'city': 'Noida', 'phone': '1'}, 'Architect'), '# P U\nArchitect | Noida | 1');
    expect(addWorkingDays(DateTime(2026, 12, 18), 5), DateTime(2026, 12, 25));
    expect(contactEmails(jd), ['talent@contoso.example']);
  });

  test('free mode keeps CV wording and puts matching bullets first', () {
    const cv = """# Priyanshu Upadhyay
+91 98765 43210
## Summary
Old summary.
## Experience
### Architect, Example Co | 2024 - 2026
- Ran weekly status meetings.
- Led SharePoint migration for 3 clients.
## Certifications
MS-102""";
    final out = assembleCv(cv, 'New summary.', 'SharePoint, Exchange Online', 'Must have SharePoint migration.',
        {'phone': '+91 98765 43210'});
    expect(out.startsWith('## Summary\nNew summary.'), isTrue);
    expect(out.contains('Old summary.'), isFalse);
    expect(out.contains('98765'), isFalse);
    expect(out.indexOf('Led SharePoint') < out.indexOf('Ran weekly'), isTrue);
    expect(out.contains('## Certifications\nMS-102'), isTrue);
  });
}
