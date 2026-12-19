import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'services/actions.dart';
import 'services/local_ai.dart';
import 'services/store.dart';
import 'ui/home.dart';
import 'ui/job_screen.dart';
import 'ui/onboarding.dart';
import 'ui/widgets.dart';

final navKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CvTailorApp());
}

class CvTailorApp extends StatefulWidget {
  const CvTailorApp({super.key});
  @override
  State<CvTailorApp> createState() => _CvTailorAppState();
}

class _CvTailorAppState extends State<CvTailorApp> {
  StreamSubscription<List<SharedMediaFile>>? _sub;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    app.load().catchError((Object e) {
      setState(() => _loadError = '$e');
    });
    initLocalAi().catchError((Object _) {}); // free mode loads lazily if this fails now
    // Sharing into the app from other apps is Android only. On iPhone it needs a share
    // extension, which a free Apple account can't sign, so jobs are added inside the app.
    if (Platform.isAndroid) {
      _sub = ReceiveSharingIntent.instance.getMediaStream().listen(_onShared, onError: (_) {});
      ReceiveSharingIntent.instance.getInitialMedia().then((files) {
        _onShared(files);
        ReceiveSharingIntent.instance.reset();
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _onShared(List<SharedMediaFile> files) async {
    if (files.isEmpty) return;
    while (!app.loaded) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final ctx = navKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    if (!app.setupDone) {
      showSnack(ctx, 'Finish setting up first, then share the job again.');
      return;
    }
    final f = files.first;
    await runWithProgress(ctx, f.type == SharedMediaType.image ? 'Reading the screenshot…' : 'Reading the job…', () async {
      final isImage = f.type == SharedMediaType.image;
      final value = f.path.trim();
      final isUrl = !isImage && RegExp(r'^https?://\S+$').hasMatch(value);
      final linkInText = RegExp(r'https?://\S+').firstMatch(value)?.group(0);
      final job = await createJob(
        imagePath: isImage ? value : '',
        url: isUrl ? value : (value.length < 300 && linkInText != null ? linkInText : ''),
        text: !isImage && !isUrl ? value : '',
      );
      final c = navKey.currentContext;
      if (c != null && c.mounted) {
        Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => JobScreen(jobId: job.id, autoTailor: true)));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navKey,
      title: 'CV Tailor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0E7C86), primary: const Color(0xFF0E7C86)),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF0B2A4A), foregroundColor: Colors.white),
        useMaterial3: true,
      ),
      home: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          if (_loadError != null) {
            return Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_loadError!))));
          }
          if (!app.loaded) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          return app.setupDone ? const HomeScreen() : const OnboardingScreen();
        },
      ),
    );
  }
}
