import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/tailor.dart';
import '../services/actions.dart';
import '../services/store.dart';
import 'widgets.dart';

class JobScreen extends StatefulWidget {
  final String jobId;
  final bool autoTailor;
  const JobScreen({super.key, required this.jobId, this.autoTailor = false});
  @override
  State<JobScreen> createState() => _JobScreenState();
}

class _JobScreenState extends State<JobScreen> {
  late Job job;
  final c = {for (final k in draftKeys) k: TextEditingController()};
  final to = TextEditingController();

  @override
  void initState() {
    super.initState();
    job = app.job(widget.jobId)!;
    _fill();
    if (widget.autoTailor && job.drafts == null && (app.engine != 'claude' || app.hasApiKey)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tailor());
    }
  }

  void _fill() {
    for (final k in draftKeys) {
      c[k]!.text = job.drafts?[k] ?? '';
    }
    to.text = job.applyTo.contains('@') ? job.applyTo : (job.contacts.isNotEmpty ? job.contacts.first : '');
  }

  Future<void> _tailor() async {
    if (job.drafts != null) {
      final again = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          content: const Text('Tailor again? This replaces your edited drafts.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Tailor again')),
          ],
        ),
      );
      if (again != true || !mounted) return;
    }
    if (app.engine == 'app') {
      await _viaMyAiApp();
      return;
    }
    final label = app.engine == 'local'
        ? 'Writing on your phone (free mode)… this can take a few minutes. Keep the app open.'
        : 'Tailoring your CV and drafts… this takes about a minute.';
    final ok = await runWithProgress(context, label, () => tailorJob(job));
    if (ok && mounted) {
      setState(_fill);
      showSnack(context, 'Drafts ready. Check the CV tab and anything flagged before sending.');
    }
  }

  /// "Open in my AI app": copy the prompt, open the person's own Claude or ChatGPT app,
  /// then paste the reply back here. It runs on their own subscription.
  Future<void> _viaMyAiApp() async {
    String prompt;
    try {
      prompt = buildAppPrompt(job);
    } catch (e) {
      showSnack(context, '$e', error: true);
      return;
    }
    final reply = TextEditingController();
    final raw = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(c).viewInsets.bottom + 16),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            const Text('Use your own AI app', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: navy)),
            const SizedBox(height: 6),
            const Text('1. Tap one button: the prompt is copied and your app opens.\n'
                '2. Paste it into a new chat and send.\n'
                '3. Copy the whole reply, come back, paste it below.'),
            const SizedBox(height: 4),
            const Text('Your phone, email and ID numbers are removed from the prompt.',
                style: TextStyle(color: Colors.black54)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: FilledButton.tonal(
                      onPressed: () => _openAiApp(prompt, 'https://claude.ai/new'), child: const Text('Open Claude'))),
              const SizedBox(width: 8),
              Expanded(
                  child: FilledButton.tonal(
                      onPressed: () => _openAiApp(prompt, 'https://chatgpt.com/'), child: const Text('Open ChatGPT'))),
            ]),
            TextButton(onPressed: () => copyText(c, prompt), child: const Text('Only copy the prompt')),
            const SizedBox(height: 8),
            TextField(
              controller: reply,
              minLines: 5,
              maxLines: 10,
              decoration: const InputDecoration(labelText: 'Paste the reply here', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            FilledButton(onPressed: () => Navigator.pop(c, reply.text), child: const Text('Use this reply')),
          ]),
        ),
      ),
    );
    if (raw == null || raw.trim().isEmpty || !mounted) return;
    final ok = await runWithProgress(context, 'Building your drafts…', () => applyAnswer(job, raw));
    if (ok && mounted) {
      setState(_fill);
      showSnack(context, 'Drafts ready. Check the CV tab and anything flagged before sending.');
    }
  }

  Future<void> _openAiApp(String prompt, String url) async {
    await Clipboard.setData(ClipboardData(text: prompt));
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _saveEdits() async {
    if (job.drafts == null) return;
    for (final k in draftKeys) {
      job.drafts![k] = c[k]!.text;
    }
    job.applyTo = to.text.trim().isEmpty ? job.applyTo : to.text.trim();
    if (job.status == 'drafted') job.status = 'reviewed';
    await recheck(job);
    if (mounted) setState(() {});
  }

  Future<void> _send() async {
    await _saveEdits();
    if (!mounted) return;
    if (job.flags.isNotEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Check before sending'),
          content: Text('${job.flags.length} item(s) in the CV aren\'t in your master CV. Send anyway?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Review first')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Open email')),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    final ok = await runWithProgress(context, 'Preparing the email and CV…', () => openEmail(job, to.text.trim()));
    if (ok && mounted) _askApplied();
  }

  void _askApplied() {
    showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        content: const Text('Did you send it? I\'ll remind you to follow up in 5 working days.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Not yet')),
          FilledButton(
            onPressed: () async {
              Navigator.pop(d);
              await markApplied(job);
              if (mounted) setState(() {});
            },
            child: const Text('Yes, I applied'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSkill(String skill) async {
    final detail = TextEditingController();
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Add "$skill" to your CV?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Only if it\'s true. Where did you use it? (optional)'),
          TextField(controller: detail),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Add, it\'s true')),
        ],
      ),
    );
    if (yes != true) return;
    var cv = app.masterCv.trimRight();
    if (!cv.contains('## Confirmed skills')) cv += '\n\n## Confirmed skills';
    app.masterCv = '$cv\n- $skill${detail.text.trim().isEmpty ? '' : ': ${detail.text.trim()}'}';
    await recheck(job);
    if (mounted) {
      setState(() {});
      showSnack(context, '"$skill" is in your master CV now. Tailor again to use it.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = job.drafts;
    final f = job.fit;
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          title: Text(job.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'delete') {
                  app.jobs.removeWhere((j) => j.id == job.id);
                  await app.save();
                  if (context.mounted) Navigator.pop(context);
                } else if (statuses.contains(v)) {
                  if (v == 'applied') {
                    await markApplied(job);
                  } else {
                    job.status = v;
                    await app.save();
                  }
                  if (mounted) setState(() {});
                }
              },
              itemBuilder: (_) => [
                for (final s in statuses) PopupMenuItem(value: s, child: Text('Mark as $s')),
                const PopupMenuItem(value: 'delete', child: Text('Delete job')),
              ],
            ),
          ],
          bottom: const TabBar(isScrollable: true, labelColor: Colors.white, unselectedLabelColor: Colors.white70, tabs: [
            Tab(text: 'Fit'), Tab(text: 'CV'), Tab(text: 'Email'), Tab(text: 'Notes'), Tab(text: 'Answers'), Tab(text: 'Post'),
          ]),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Row(children: [
              Expanded(
                child: OutlinedButton(onPressed: _tailor, child: Text(d == null ? 'Tailor CV' : 'Tailor again')),
              ),
              if (d != null) ...[
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Share CV PDF',
                  onPressed: () async {
                    await _saveEdits();
                    if (context.mounted) await runWithProgress(context, 'Building the PDF…', () => sharePdf(job));
                  },
                  icon: const Icon(Icons.picture_as_pdf),
                ),
                const SizedBox(width: 8),
                Expanded(child: FilledButton.icon(onPressed: _send, icon: const Icon(Icons.send), label: const Text('Email it'))),
              ],
            ]),
          ),
        ),
        body: TabBarView(children: [
          // Fit
          ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              FitPill(f?.score),
              const SizedBox(width: 10),
              Expanded(child: Text([job.company, job.location, job.status].where((s) => s.isNotEmpty).join(' · '))),
            ]),
            if ((d?['fit_line'] ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(d!['fit_line']!)),
            if (job.applyTo.startsWith('http'))
              TextButton.icon(
                onPressed: () => launchUrl(Uri.parse(job.applyTo), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Open the apply page'),
              ),
            const SizedBox(height: 12),
            if (job.flags.isNotEmpty) ...[
              const Text('Check before sending', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFB3261E))),
              for (final fl in job.flags)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.warning_amber, color: Color(0xFFB3261E)),
                  title: Text(fl.item),
                  subtitle: Text('${fl.why} Remove it from the CV tab, or add it to your CV if it\'s true.'),
                ),
            ] else if (d != null)
              const Text('Nothing in the tailored CV goes beyond your master CV.', style: TextStyle(color: Color(0xFF1D7A3E))),
            const SizedBox(height: 12),
            if (f != null) ...[
              const Text('Must-haves', style: TextStyle(fontWeight: FontWeight.w700)),
              _chips(f.must),
              const Text('Nice to have', style: TextStyle(fontWeight: FontWeight.w700)),
              _chips(f.nice),
              if (f.certs.isNotEmpty) ...[
                const Text('Certifications asked', style: TextStyle(fontWeight: FontWeight.w700)),
                _chips(f.certs, confirm: false),
              ],
              Text('Years asked: ${f.yearsAsked ?? 'not stated'} · in your CV: ${f.yearsHave ?? 'not found'}',
                  style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 6),
              const Text('Green is in your CV, red isn\'t. Tap a red one only if you really have it.',
                  style: TextStyle(color: Colors.black54)),
            ],
            if ((d?['keywords'] ?? '').isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Keywords', style: TextStyle(fontWeight: FontWeight.w700)),
              Text(d!['keywords']!),
            ],
          ]),
          // CV
          _draftTab(d, [
            TextField(controller: c['cv_title'], decoration: const InputDecoration(labelText: 'Title line')),
            const SizedBox(height: 10),
            CopyBlock(label: 'Tailored CV (name and contact line are added to the PDF)', controller: c['cv']!, minLines: 18),
          ]),
          // Email
          _draftTab(d, [
            TextField(controller: to, decoration: const InputDecoration(labelText: 'To (recruiter email)')),
            const SizedBox(height: 10),
            TextField(controller: c['email_subject'], decoration: const InputDecoration(labelText: 'Subject')),
            const SizedBox(height: 10),
            CopyBlock(label: 'Email', controller: c['email_body']!, minLines: 12),
            const SizedBox(height: 8),
            const Text('"Email it" opens your mail app with this text and the CV PDF attached. You press Send there.',
                style: TextStyle(color: Colors.black54)),
          ]),
          // Notes
          _draftTab(d, [
            CopyBlock(label: 'Cover note', controller: c['cover_note']!, minLines: 10),
            const SizedBox(height: 16),
            CopyBlock(label: 'LinkedIn note', controller: c['linkedin_note']!, minLines: 4),
          ]),
          // Answers
          ListView(padding: const EdgeInsets.all(16), children: [
            if (d != null) CopyBlock(label: 'Written answers', controller: c['form_answers']!, minLines: 10),
            const SizedBox(height: 16),
            const Text('From your details (never sent to the AI)', style: TextStyle(fontWeight: FontWeight.w700, color: teal)),
            for (final e in profileFields.entries)
              if ((app.profile[e.key] ?? '').isNotEmpty && !e.key.endsWith('Last4'))
                ListTile(
                  dense: true,
                  title: Text(app.profile[e.key]!),
                  subtitle: Text(e.value),
                  trailing: IconButton(icon: const Icon(Icons.copy), onPressed: () => copyText(context, app.profile[e.key]!)),
                ),
          ]),
          // Post
          ListView(padding: const EdgeInsets.all(16), children: [
            Text('Source: ${job.source}', style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 8),
            SelectableText(job.jd),
          ]),
        ]),
      ),
    );
  }

  Widget _draftTab(Map<String, String>? d, List<Widget> children) {
    if (d == null) {
      return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Tap Tailor CV to write the drafts.')));
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      ...children,
      const SizedBox(height: 12),
      Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _saveEdits, child: const Text('Save edits'))),
    ]);
  }

  Widget _chips(List<dynamic> hits, {bool confirm = true}) {
    if (hits.isEmpty) return const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('none found'));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final h in hits)
          ActionChip(
            label: Text(h.skill as String),
            backgroundColor: (h.covered as bool) ? const Color(0xFFDFF3E6) : const Color(0xFFFDECEA),
            onPressed: (!(h.covered as bool) && confirm) ? () => _confirmSkill(h.skill as String) : null,
          ),
      ]),
    );
  }
}
