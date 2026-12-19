import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const navy = Color(0xFF0B2A4A);
const teal = Color(0xFF0E7C86);

void showSnack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: error ? const Color(0xFFB3261E) : null,
    duration: Duration(seconds: error ? 6 : 3),
  ));
}

Future<void> copyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showSnack(context, 'Copied.');
}

/// Shows a blocking progress dialog while [work] runs; shows the error as a snackbar.
Future<bool> runWithProgress(BuildContext context, String label, Future<void> Function() work) async {
  final nav = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 20),
          Expanded(child: Text(label)),
        ]),
      ),
    ),
  );
  try {
    await work();
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(
        content: Text('$e'), backgroundColor: const Color(0xFFB3261E), duration: const Duration(seconds: 6)));
    return false;
  } finally {
    nav.pop();
  }
}

class FitPill extends StatelessWidget {
  final int? score;
  const FitPill(this.score, {super.key});
  @override
  Widget build(BuildContext context) {
    final s = score;
    final (bg, fg) = s == null
        ? (const Color(0xFFEEF2F6), Colors.black54)
        : s >= 70
            ? (const Color(0xFFDFF3E6), const Color(0xFF1D7A3E))
            : s >= 45
                ? (const Color(0xFFFFF1DC), const Color(0xFFB25B00))
                : (const Color(0xFFFDECEA), const Color(0xFFB3261E));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(s == null ? 'n/a' : '$s%', style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
    );
  }
}

class CopyBlock extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final int minLines;
  const CopyBlock({super.key, required this.label, required this.controller, this.minLines = 6});
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, color: teal))),
        TextButton.icon(
            onPressed: () => copyText(context, controller.text), icon: const Icon(Icons.copy, size: 18), label: const Text('Copy')),
      ]),
      TextField(
        controller: controller,
        minLines: minLines,
        maxLines: null,
        style: const TextStyle(fontSize: 14),
        decoration: const InputDecoration(border: OutlineInputBorder()),
      ),
    ]);
  }
}
