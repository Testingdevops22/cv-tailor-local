import 'dart:io' show Platform;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/ingest.dart';
import '../services/local_ai.dart';
import '../services/store.dart';
import 'widgets.dart';

/// First run: how the app writes (free on-phone or your own paid AI), your CV, your details,
/// then the download or the key.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int step = 0;
  String engine = app.engine;
  final cv = TextEditingController();
  final fields = {for (final k in profileFields.keys) k: TextEditingController()};
  final apiKey = TextEditingController();
  int? downloadPercent;
  bool modelReady = app.settings['localModelReady'] == '1';

  @override
  void initState() {
    super.initState();
    cv.text = app.masterCv;
    for (final e in fields.entries) {
      e.value.text = app.profile[e.key] ?? '';
    }
  }

  Future<void> pickCv() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['docx', 'pdf', 'txt', 'md']);
    if (f == null) return;
    try {
      cv.text = cvFromBytes(f.name, await f.readAsBytes());
      prefillFromCv(cv.text);
      setState(() {});
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    }
  }

  /// Fills empty profile fields from what the CV shows; you check them on the next screen.
  void prefillFromCv(String text) {
    void put(String k, String? v) {
      if (v != null && v.trim().isNotEmpty && fields[k]!.text.isEmpty) fields[k]!.text = v.trim();
    }

    final firstLine = text.split('\n').map((l) => l.replaceFirst(RegExp(r'^#+\s*'), '').trim()).firstWhere(
        (l) => l.isNotEmpty && l.length < 50 && !l.contains('@') && !RegExp(r'\d{5}').hasMatch(l),
        orElse: () => '');
    put('fullName', firstLine);
    put('email', RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+').firstMatch(text)?.group(0));
    put('phone', RegExp(r'(?:\+91[\s-]?)?[6-9]\d{4}[\s-]?\d{5}').firstMatch(text)?.group(0));
    put('linkedin',
        RegExp(r'(?:https?://)?(?:www\.)?linkedin\.com/in/[\w-]+/?', caseSensitive: false).firstMatch(text)?.group(0));
    put('github', RegExp(r'(?:https?://)?github\.com/[\w-]+', caseSensitive: false).firstMatch(text)?.group(0));
  }

  Future<void> next() async {
    if (step == 0) {
      app.settings['engine'] = engine;
      await app.save();
    } else if (step == 1) {
      if (cv.text.trim().length < 200) {
        showSnack(context, 'Upload your CV file or paste the full text first.', error: true);
        return;
      }
      app.masterCv = cv.text.trim();
      prefillFromCv(cv.text);
      await app.save();
    } else if (step == 2) {
      if (fields['fullName']!.text.trim().isEmpty) {
        showSnack(context, 'Add your full name.', error: true);
        return;
      }
      await app.setProfile({for (final e in fields.entries) e.key: e.value.text});
    }
    setState(() => step++);
  }

  Future<void> download() async {
    setState(() => downloadPercent = 0);
    try {
      await ensureLocalModel(onProgress: (p) {
        if (mounted) setState(() => downloadPercent = p);
      });
      app.settings['localModelReady'] = '1';
      await app.save();
      if (mounted) setState(() => modelReady = true);
    } catch (e) {
      if (mounted) {
        setState(() => downloadPercent = null);
        showSnack(context, 'The download stopped: $e. Check Wi-Fi and try again.', error: true);
      }
    }
  }

  Future<void> finish() async {
    if (engine == 'claude') {
      if (apiKey.text.trim().isEmpty && !app.hasApiKey) {
        showSnack(context, 'Paste your Claude API key, or go back and pick the free mode.', error: true);
        return;
      }
      if (apiKey.text.trim().isNotEmpty) await app.setApiKey(apiKey.text);
    }
    app.settings['onboarded'] = '1';
    await app.save(); // setupDone is now true, so the app moves to the home screen
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['How it writes', 'Your CV', 'Your details', engine == 'local' ? 'Free mode' : engine == 'app' ? 'Your AI app' : 'Your AI key'];
    return Scaffold(
      appBar: AppBar(
        title: Text('Set up · ${titles[step.clamp(0, 3)]}'),
        leading: step > 0 ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => step--)) : null,
      ),
      body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
        LinearProgressIndicator(value: (step + 1) / 4, color: teal),
        const SizedBox(height: 20),
        if (step == 0) ..._choiceStep(),
        if (step == 1) ..._cvStep(),
        if (step == 2) ..._profileStep(),
        if (step >= 3) ...(engine == 'local' ? _localStep() : engine == 'app' ? _appStep() : _keyStep()),
      ])),
    );
  }

  Widget _option(String value, IconData icon, String title, List<String> points) {
    final selected = engine == value;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? teal : const Color(0xFFDDE3EA), width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => engine = value),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: teal),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(icon, size: 20, color: navy),
                  const SizedBox(width: 6),
                  Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: navy))),
                ]),
                const SizedBox(height: 6),
                for (final p in points)
                  Padding(padding: const EdgeInsets.only(bottom: 3), child: Text('• $p')),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _choiceStep() => [
        const Text('CV Tailor turns a job post into a tailored CV and application drafts. Choose how it writes. '
            'You can change this any time in Settings.'),
        const SizedBox(height: 16),
        _option('local', Platform.isIOS ? Icons.phone_iphone : Icons.phone_android, 'Free, on this phone (no subscription)', [
          'No account, no key, no cost.',
          'Works offline after a one-time $localModelSizeGb download (use Wi-Fi).',
          'Nothing leaves your phone.',
          'Simpler writing; keeps your CV wording and reorders it for each job.',
          if (Platform.isIOS)
            'Needs a recent iPhone with 8 GB memory (iPhone 15 Pro or newer). If the app closes while writing, pick another option in Settings.'
          else
            'Needs Android 11 or newer and a recent phone.',
        ]),
        const SizedBox(height: 10),
        _option('claude', Icons.workspace_premium, 'Connect your paid AI (best writing)', [
          'Uses your own Claude API key, billed per use by Anthropic.',
          'A Claude chat subscription (Pro or Max) can\'t be connected to other apps, so it needs an API key from the Claude Console.',
          'Rewrites your CV and messages for each job, in about a minute.',
          'Sends the job post and your CV with phone, email and ID numbers removed.',
        ]),
        const SizedBox(height: 10),
        _option('app', Icons.open_in_new, 'Use my Claude or ChatGPT app (your chat subscription)', [
          'For a Claude or ChatGPT subscription you already have.',
          'One tap copies the prompt and opens your own app, signed in as you.',
          'You paste the reply back, and CV Tailor builds the CV, email and answers.',
          'Phone, email and ID numbers are removed from the prompt.',
        ]),
        const SizedBox(height: 16),
        FilledButton(onPressed: next, child: const Text('Continue')),
      ];

  List<Widget> _cvStep() => [
        const Text('Add your full CV. Tailored versions only reword and reorder what is in it; they never add to it.'),
        const SizedBox(height: 16),
        FilledButton.icon(
            onPressed: pickCv, icon: const Icon(Icons.upload_file), label: const Text('Upload Word, PDF or text file')),
        const SizedBox(height: 12),
        const Text('Or paste it here, and fix anything the import missed:'),
        const SizedBox(height: 8),
        TextField(controller: cv, minLines: 10, maxLines: 20, decoration: const InputDecoration(border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton(onPressed: next, child: const Text('Next')),
      ];

  List<Widget> _profileStep() => [
        const Text('Stored encrypted on this phone. Phone, email, address, birth date and pay are never sent to any AI; '
            'the app adds them to your CV and forms itself.'),
        const SizedBox(height: 12),
        for (final e in profileFields.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              controller: fields[e.key],
              maxLength: e.key.endsWith('Last4') ? 4 : null,
              decoration: InputDecoration(labelText: e.value, border: const OutlineInputBorder()),
            ),
          ),
        FilledButton(onPressed: next, child: const Text('Next')),
      ];

  List<Widget> _localStep() => [
        Text('Free mode runs $localModelName inside the app. Download it once now ($localModelSizeGb, Wi-Fi recommended), '
            'or skip and it downloads the first time you tailor a CV.'),
        const SizedBox(height: 16),
        if (modelReady)
          const Text('The model is ready on this phone.', style: TextStyle(color: Color(0xFF1D7A3E), fontWeight: FontWeight.w600))
        else if (downloadPercent != null) ...[
          LinearProgressIndicator(value: downloadPercent! / 100, color: teal),
          const SizedBox(height: 6),
          Text('Downloading… $downloadPercent%. Keep the app open.'),
        ] else
          FilledButton.icon(onPressed: download, icon: const Icon(Icons.download), label: const Text('Download now')),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: downloadPercent != null && !modelReady ? null : finish,
            child: Text(modelReady ? 'Finish' : 'Finish, download later')),
      ];

  List<Widget> _appStep() => [
        const Text('When you tailor a job, CV Tailor copies a ready prompt and opens your Claude or ChatGPT app. '
            'Paste it into a new chat, send it, copy the whole reply and paste it back into CV Tailor.'),
        const SizedBox(height: 8),
        const Text('It runs on your own subscription. Keep your AI app installed and signed in.',
            style: TextStyle(color: Colors.black54)),
        const SizedBox(height: 16),
        FilledButton(onPressed: finish, child: const Text('Finish')),
      ];

  List<Widget> _keyStep() => [
        const Text('Paste your Claude API key. It is billed per use by Anthropic, and you can set a monthly spend limit '
            'in the Claude Console.'),
        TextButton(
          onPressed: () =>
              launchUrl(Uri.parse('https://platform.claude.com/settings/keys'), mode: LaunchMode.externalApplication),
          child: const Text('Get an API key in the Claude Console'),
        ),
        TextField(
          controller: apiKey,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Claude API key', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 6),
        const Text('Kept in the phone\'s secure storage, never shown again.', style: TextStyle(color: Colors.black54)),
        const SizedBox(height: 16),
        FilledButton(onPressed: finish, child: const Text('Finish')),
      ];
}
