import 'dart:io' show Platform;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/actions.dart';
import '../services/store.dart';
import 'job_screen.dart';
import 'settings.dart';
import 'widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _add(BuildContext context, {String text = '', String url = '', String image = ''}) async {
    String? id;
    final ok = await runWithProgress(context, image.isNotEmpty ? 'Reading the screenshot…' : 'Reading the job…', () async {
      id = (await createJob(text: text, url: url, imagePath: image)).id;
    });
    if (ok && id != null && context.mounted) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => JobScreen(jobId: id!, autoTailor: true)));
    }
  }

  Future<void> _newJob(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              title: const Text('Add a job'),
              subtitle: Text(Platform.isAndroid
                  ? 'Tip: from LinkedIn, Naukri or Photos, tap Share and pick CV Tailor.'
                  : 'Tip: take a screenshot of the job, or copy its link, then add it here.')),
          ListTile(leading: const Icon(Icons.image), title: const Text('Screenshot'), onTap: () => Navigator.pop(c, 'image')),
          ListTile(leading: const Icon(Icons.link), title: const Text('Link'), onTap: () => Navigator.pop(c, 'url')),
          ListTile(leading: const Icon(Icons.notes), title: const Text('Paste text'), onTap: () => Navigator.pop(c, 'text')),
        ]),
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'image') {
      final picked = await FilePicker.pickFile(type: FileType.image);
      final path = picked?.path;
      if (path != null && context.mounted) await _add(context, image: path);
      return;
    }
    final ctrl = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(choice == 'url' ? 'Job link' : 'Job description'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          minLines: choice == 'url' ? 1 : 6,
          maxLines: choice == 'url' ? 2 : 14,
          decoration: InputDecoration(hintText: choice == 'url' ? 'https://…' : 'Paste the full job description'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Read job')),
        ],
      ),
    );
    if (value == null || value.trim().isEmpty || !context.mounted) return;
    await _add(context, url: choice == 'url' ? value : '', text: choice == 'text' ? value : '');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final due = app.jobs.where((j) => j.followUpDue).length;
        return Scaffold(
          appBar: AppBar(title: const Text('CV Tailor'), actions: [
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
            ),
          ]),
          floatingActionButton: FloatingActionButton.extended(
              onPressed: () => _newJob(context), icon: const Icon(Icons.add), label: const Text('New job')),
          body: app.jobs.isEmpty
              ? Center(
                  child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    Platform.isAndroid
                        ? 'No jobs yet.\n\nShare a job screenshot or link to CV Tailor from any app, or tap New job.'
                        : 'No jobs yet.\n\nTap New job and pick a screenshot of the job, or paste its link.',
                    textAlign: TextAlign.center,
                  ),
                ))
              : ListView(padding: const EdgeInsets.only(bottom: 90), children: [
                  if (app.engine == 'claude' && !app.hasApiKey)
                    const MaterialBanner(
                        content: Text('Add your Claude API key in Settings, or switch to free mode.'),
                        actions: [SizedBox()]),
                  if (due > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Text('$due follow-up${due == 1 ? '' : 's'} due', style: const TextStyle(color: Color(0xFFB3261E))),
                    ),
                  for (final j in app.jobs)
                    Card(
                      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: ListTile(
                        title: Text(j.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text([
                          if (j.company.isNotEmpty) j.company,
                          j.status,
                          if (j.followUp != null && j.status == 'applied') 'follow up ${j.followUp}',
                        ].join(' · ')),
                        trailing: FitPill(j.fit?.score),
                        onTap: () =>
                            Navigator.push(context, MaterialPageRoute<void>(builder: (_) => JobScreen(jobId: j.id))),
                      ),
                    ),
                ]),
        );
      },
    );
  }
}
