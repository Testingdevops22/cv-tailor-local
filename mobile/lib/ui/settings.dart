import 'package:flutter/material.dart';

import '../services/local_ai.dart';
import '../services/store.dart';
import 'widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final apiKey = TextEditingController();
  final model = TextEditingController(text: app.settings['model']);
  String effort = app.settings['effort'] ?? 'medium';
  String engine = app.engine;
  final cv = TextEditingController(text: app.masterCv);
  final fields = {for (final k in profileFields.keys) k: TextEditingController(text: app.profile[k] ?? '')};

  Future<void> save() async {
    if (apiKey.text.trim().isNotEmpty) await app.setApiKey(apiKey.text);
    app.settings['model'] = model.text.trim().isEmpty ? 'claude-opus-5-5' : model.text.trim();
    app.settings['effort'] = effort;
    app.settings['engine'] = engine;
    if (cv.text.trim().length >= 200) app.masterCv = cv.text.trim();
    await app.setProfile({for (final e in fields.entries) e.key: e.value.text});
    apiKey.clear();
    if (mounted) showSnack(context, 'Saved, encrypted on this phone.');
  }

  Future<void> wipe() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete everything?'),
        content: const Text('This removes your CV, details, jobs and API key from this phone. It cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete everything')),
        ],
      ),
    );
    if (yes == true) {
      await app.deleteAll();
      app.settings.remove('onboarded');
      await app.save();
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings'), actions: [IconButton(icon: const Icon(Icons.save), onPressed: save)]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('How it writes', style: TextStyle(fontWeight: FontWeight.w700, color: navy, fontSize: 16)),
        RadioListTile<String>(
          value: 'local',
          groupValue: engine,
          onChanged: (v) => setState(() => engine = v!),
          title: const Text('Free, on this phone'),
          subtitle: Text('$localModelName, offline, no cost. One-time $localModelSizeGb download.'),
        ),
        RadioListTile<String>(
          value: 'claude',
          groupValue: engine,
          onChanged: (v) => setState(() => engine = v!),
          title: const Text('Your Claude API key (best writing)'),
          subtitle: const Text('Billed per use by Anthropic. A Claude chat subscription can\'t be connected.'),
        ),
        RadioListTile<String>(
          value: 'app',
          groupValue: engine,
          onChanged: (v) => setState(() => engine = v!),
          title: const Text('My Claude or ChatGPT app'),
          subtitle: const Text('Uses your chat subscription: copy the prompt, paste the reply back.'),
        ),
        const SizedBox(height: 8),
        Text(app.hasApiKey ? 'Claude API key saved. Enter a new one to replace it.' : 'No Claude API key yet.'),
        const SizedBox(height: 8),
        TextField(
            controller: apiKey,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Claude API key', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: model, decoration: const InputDecoration(labelText: 'Model', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: effort,
          decoration: const InputDecoration(labelText: 'Effort (higher writes more carefully, costs more)', border: OutlineInputBorder()),
          items: const [
            DropdownMenuItem(value: 'low', child: Text('Low')),
            DropdownMenuItem(value: 'medium', child: Text('Medium')),
            DropdownMenuItem(value: 'high', child: Text('High')),
          ],
          onChanged: (v) => setState(() => effort = v ?? 'medium'),
        ),
        const Divider(height: 32),
        const Text('Your details', style: TextStyle(fontWeight: FontWeight.w700, color: navy, fontSize: 16)),
        const SizedBox(height: 8),
        for (final e in profileFields.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              controller: fields[e.key],
              maxLength: e.key.endsWith('Last4') ? 4 : null,
              decoration: InputDecoration(labelText: e.value, border: const OutlineInputBorder()),
            ),
          ),
        const Divider(height: 32),
        const Text('Master CV', style: TextStyle(fontWeight: FontWeight.w700, color: navy, fontSize: 16)),
        const SizedBox(height: 8),
        TextField(controller: cv, minLines: 8, maxLines: 30, decoration: const InputDecoration(border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton(onPressed: save, child: const Text('Save')),
        const SizedBox(height: 24),
        OutlinedButton(onPressed: wipe, child: const Text('Delete all my data from this phone')),
      ]),
    );
  }
}
