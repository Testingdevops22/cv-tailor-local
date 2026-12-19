/// What the app does with a job: read it in, tailor it, build the PDF and hand it to Mail.
import 'dart:io';
import 'dart:math';

import 'package:flutter_email_sender/flutter_email_sender.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../core/fit.dart' as fit;
import '../core/privacy.dart';
import '../core/tailor.dart';
import 'ai.dart';
import 'ingest.dart';
import 'local_ai.dart';
import 'store.dart';

String _id() => List.generate(10, (_) => Random.secure().nextInt(36).toRadixString(36)).join();

Future<Job> createJob({String text = '', String url = '', String imagePath = ''}) async {
  String jd, source;
  if (imagePath.isNotEmpty) {
    jd = await textFromImage(imagePath);
    source = 'screenshot';
  } else if (url.trim().isNotEmpty) {
    jd = await textFromUrl(url.trim());
    source = url.trim();
  } else if (text.trim().length >= 80) {
    jd = text.trim();
    source = 'pasted text';
  } else {
    throw IngestError('Share a screenshot, a link, or paste the job text.');
  }
  final f = app.masterCv.isEmpty ? null : fit.score(jd, app.masterCv);
  final contacts = contactEmails(jd);
  final job = Job(
    id: _id(),
    created: DateTime.now().toIso8601String().substring(0, 19),
    source: source,
    jd: jd,
    title: guessTitle(jd),
    fit: f,
    contacts: contacts,
    applyTo: contacts.isNotEmpty ? contacts.first : (source.startsWith('http') ? source : ''),
  );
  app.jobs.insert(0, job);
  await app.save();
  return job;
}

Future<Job> tailorJob(Job job) async {
  if (app.masterCv.trim().isEmpty) throw AiError('Add your CV first.');
  final f = fit.score(job.jd, app.masterCv);
  Map<String, String> drafts;
  final jobInfo = <String, String>{};
  if (app.engine == 'local') {
    final d = await tailorLocally(masterCv: app.masterCv, jd: job.jd, f: f, profile: app.profile, jobTitle: job.title);
    jobInfo['title'] = d.remove('_title') ?? '';
    jobInfo['company'] = d.remove('_company') ?? '';
    drafts = d;
  } else {
    final key = await app.apiKey();
    if (key == null || key.isEmpty) throw AiError('Add your Claude API key in Settings, or switch to free mode.');
    final user = buildUserMessage(app.masterCv, job.jd, f, app.profile);
    final left = leaks(user, app.profile);
    if (left.isNotEmpty) {
      throw AiError('Stopped before sending: private details still present (${left.join(', ')}).');
    }
    final raw = await askClaude(
      apiKey: key,
      model: app.settings['model'] ?? 'claude-opus-5-5',
      effort: app.settings['effort'] ?? 'medium',
      system: tailorPrompt,
      user: user,
    );
    return applyAnswer(job, raw);
  }
  return _finish(job, f, drafts, jobInfo);
}

/// The full prompt for "Open in my AI app": copied to the clipboard and pasted into the person's
/// own Claude or ChatGPT app, which runs it on their own subscription.
String buildAppPrompt(Job job) {
  final f = fit.score(job.jd, app.masterCv);
  final user = buildUserMessage(app.masterCv, job.jd, f, app.profile);
  final left = leaks(user, app.profile);
  if (left.isNotEmpty) {
    throw AiError('Stopped: private details still present (${left.join(', ')}).');
  }
  return '$tailorPrompt\n\n---\n\n$user';
}

/// Takes the reply from Claude (API or the person's own AI app) and turns it into drafts.
Future<Job> applyAnswer(Job job, String raw) async {
  final p = parseAnswer(raw);
  if ((p.drafts['cv'] ?? '').isEmpty) {
    throw AiError("That reply doesn't have the CV part. Copy the whole reply from your AI app and paste it again.");
  }
  return _finish(job, fit.score(job.jd, app.masterCv), p.drafts, p.job);
}

Future<Job> _finish(Job job, fit.FitResult f, Map<String, String> drafts, Map<String, String> jobInfo) async {
  drafts['email_body'] = '${(drafts['email_body'] ?? '').trimRight()}\n\n--\n${signature(app.profile)}';
  job
    ..drafts = drafts
    ..fit = f
    ..flags = truthCheck(drafts['cv'] ?? '', app.masterCv)
    ..status = 'drafted';
  if ((jobInfo['title'] ?? '').isNotEmpty) job.title = jobInfo['title']!;
  if ((jobInfo['company'] ?? '').isNotEmpty) job.company = jobInfo['company']!;
  if ((jobInfo['location'] ?? '').isNotEmpty) job.location = jobInfo['location']!;
  final apply = jobInfo['apply'] ?? '';
  if (apply.isNotEmpty && job.applyTo.isEmpty) job.applyTo = apply;
  await app.save();
  return job;
}

Future<void> recheck(Job job) async {
  if (job.drafts != null) job.flags = truthCheck(job.drafts!['cv'] ?? '', app.masterCv);
  await app.save();
}

Future<void> markApplied(Job job) async {
  final now = DateTime.now();
  job
    ..status = 'applied'
    ..appliedOn = now.toIso8601String().substring(0, 10)
    ..followUp = addWorkingDays(now, 5).toIso8601String().substring(0, 10);
  await app.save();
}

String _pdfSafe(String s) => s
    .replaceAll('₹', 'INR ')
    .replaceAll(RegExp('[\u2018\u2019]'), "'")
    .replaceAll(RegExp('[\u201C\u201D]'), '"')
    .replaceAll(RegExp('[^\x09\x0A\x0D\x20-\x7E\u00A0-\u00FF\u2013\u2014\u2022]'), '');

/// Builds the tailored CV as a one-column PDF that applicant tracking systems read well.
Future<File> buildCvPdf(Job job) async {
  final md = '${cvHeader(app.profile, job.drafts?['cv_title'] ?? '')}\n\n${job.drafts?['cv'] ?? ''}';
  const navy = PdfColor.fromInt(0xFF0B2A4A), teal = PdfColor.fromInt(0xFF0E7C86);
  final widgets = <pw.Widget>[];
  for (final raw in md.split('\n')) {
    final line = _pdfSafe(raw.trimRight());
    if (line.trim().isEmpty) continue;
    if (line.startsWith('# ')) {
      widgets.add(pw.Text(line.substring(2),
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: navy)));
    } else if (line.startsWith('## ')) {
      widgets.add(pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10, bottom: 3),
          child: pw.Text(line.substring(3).toUpperCase(),
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: teal))));
    } else if (line.startsWith('### ')) {
      widgets.add(pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6, bottom: 1),
          child: pw.Text(line.substring(4),
              style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: navy))));
    } else if (RegExp(r'^\s*[-*•]\s+').hasMatch(line)) {
      widgets.add(pw.Padding(
          padding: const pw.EdgeInsets.only(left: 10, bottom: 2),
          child: pw.Bullet(text: line.replaceFirst(RegExp(r'^\s*[-*•]\s+'), '').replaceAll('**', ''),
              style: const pw.TextStyle(fontSize: 10))));
    } else {
      widgets.add(pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 2),
          child: pw.Text(line.replaceAll('**', ''), style: const pw.TextStyle(fontSize: 10, lineSpacing: 2))));
    }
  }
  final doc = pw.Document(title: 'CV');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.symmetric(horizontal: 50, vertical: 42),
    build: (_) => widgets,
  ));
  final dir = await getApplicationDocumentsDirectory();
  final name = '${app.profile['fullName'] ?? 'CV'} ${job.company} ${job.title}'
      .replaceAll(RegExp(r'[^\w-]+'), '-')
      .replaceAll(RegExp(r'-+'), '-');
  final file = File('${dir.path}/${name.length > 80 ? name.substring(0, 80) : name}.pdf');
  await file.writeAsBytes(await doc.save(), flush: true);
  return file;
}

/// Opens the phone's mail app with the email written and the CV attached. You press Send there.
Future<void> openEmail(Job job, String to) async {
  final pdf = await buildCvPdf(job);
  final subject = job.drafts?['email_subject'] ?? '';
  final body = job.drafts?['email_body'] ?? '';
  try {
    await FlutterEmailSender.send(Email(
      subject: subject,
      body: body,
      recipients: to.isEmpty ? [] : [to],
      attachmentPaths: [pdf.path],
      isHTML: false,
    ));
  } catch (_) {
    // On iPhone this fails when Apple Mail has no account. Hand the CV and the email
    // text to the share sheet instead, so Gmail or Outlook can send it. Nothing is sent
    // until you press Send in that app.
    if (!Platform.isIOS) rethrow;
    final text = [if (to.isNotEmpty) 'To: $to', if (subject.isNotEmpty) 'Subject: $subject', '', body].join('\n');
    await SharePlus.instance.share(ShareParams(
      files: [XFile(pdf.path, mimeType: 'application/pdf')],
      subject: subject,
      text: text,
    ));
  }
}

/// Shares the CV PDF to any app (Gmail, WhatsApp, Drive, a portal's upload).
Future<void> sharePdf(Job job) async {
  final pdf = await buildCvPdf(job);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(pdf.path, mimeType: 'application/pdf')],
    subject: job.drafts?['email_subject'],
  ));
}
