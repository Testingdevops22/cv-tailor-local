/// Getting text in: your CV (Word, PDF, text) and job posts (screenshot, link, text).
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:http/http.dart' as http;
import 'package:syncfusion_flutter_pdf/pdf.dart';

class IngestError implements Exception {
  final String message;
  IngestError(this.message);
  @override
  String toString() => message;
}

String cvFromBytes(String fileName, List<int> bytes) {
  final name = fileName.toLowerCase();
  if (name.endsWith('.docx')) return _docxText(bytes);
  if (name.endsWith('.pdf')) {
    final doc = PdfDocument(inputBytes: bytes);
    final text = PdfTextExtractor(doc).extractText();
    doc.dispose();
    return text.trim();
  }
  if (name.endsWith('.txt') || name.endsWith('.md')) return utf8.decode(bytes, allowMalformed: true);
  throw IngestError('Use a Word (.docx), PDF or text file for your CV.');
}

String _docxText(List<int> bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  final file = zip.findFile('word/document.xml');
  if (file == null) throw IngestError("That Word file couldn't be read.");
  final xml = utf8.decode(file.content as List<int>, allowMalformed: true);
  final out = StringBuffer();
  for (final p in RegExp(r'<w:p[ >][\s\S]*?</w:p>').allMatches(xml)) {
    final para = p.group(0)!;
    final style = RegExp(r'<w:pStyle w:val="([^"]+)"').firstMatch(para)?.group(1)?.toLowerCase() ?? '';
    final text = RegExp(r'<w:t[^>]*>([^<]*)</w:t>').allMatches(para).map((m) => _unxml(m.group(1)!)).join();
    if (text.trim().isEmpty) continue;
    if (style.startsWith('heading1') || style == 'title') {
      out.writeln('# $text');
    } else if (style.startsWith('heading')) {
      out.writeln('## $text');
    } else if (para.contains('<w:numPr>') || style.contains('list')) {
      out.writeln('- $text');
    } else {
      out.writeln(text);
    }
  }
  return out.toString().trim();
}

String _unxml(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

/// Reads a screenshot on the device (Google ML Kit). Nothing is uploaded.
Future<String> textFromImage(String path) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    final text = result.text.trim();
    if (text.length < 80) {
      throw IngestError('I could read very little text in that screenshot. Try a clearer one, or paste the text.');
    }
    return text;
  } finally {
    await recognizer.close();
  }
}

final _loginWall = RegExp(r'\b(sign in|log in|login|join now|create an account|captcha|enable javascript)\b', caseSensitive: false);

Future<String> textFromUrl(String url) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) {
    throw IngestError("That doesn't look like a web link. It should start with https://");
  }
  http.Response res;
  try {
    res = await http.get(uri, headers: {
      'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
      'Accept-Language': 'en-IN,en;q=0.9',
    }).timeout(const Duration(seconds: 25));
  } on Exception {
    throw IngestError("Couldn't open that link. Share a screenshot of the job, or paste its text.");
  }
  if (res.statusCode >= 400) {
    throw IngestError('The site answered ${res.statusCode}. Share a screenshot of the job, or paste its text.');
  }
  final text = htmlToText(utf8.decode(res.bodyBytes, allowMalformed: true));
  if (text.length < 400 || (text.length < 1500 && _loginWall.allMatches(text).length >= 2)) {
    throw IngestError('That page needs a sign-in or loads the job with scripts, so I can\'t read it. '
        'Share a screenshot of the job instead.');
  }
  return text;
}

String htmlToText(String html) {
  var s = html.replaceAll(RegExp(r'<(script|style|noscript|svg|nav|footer|header)[\s\S]*?</\1>', caseSensitive: false), ' ');
  s = s.replaceAll(RegExp(r'<(br|/p|/div|/li|/h\d|/tr)[^>]*>', caseSensitive: false), '\n');
  s = s.replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n- ');
  s = s.replaceAll(RegExp(r'<[^>]+>'), ' ');
  s = _unxml(s).replaceAll('&nbsp;', ' ').replaceAll(RegExp(r'&#\d+;'), ' ');
  final lines = s.split('\n').map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim()).where((l) => l.isNotEmpty);
  final out = lines.join('\n');
  return out.length > 20000 ? out.substring(0, 20000) : out;
}

/// Pulls a likely title from the first lines of a job post.
String guessTitle(String jd) {
  for (final l in jd.split('\n')) {
    final t = l.trim();
    if (t.length >= 4 && t.length <= 90) return t;
  }
  return 'Job';
}

Future<void> deleteQuietly(String path) async {
  try {
    await File(path).delete();
  } catch (_) {}
}
