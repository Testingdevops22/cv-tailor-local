/// Everything the app knows lives in one encrypted file on this device (AES-GCM).
/// The key, and your Claude API key, sit in the phone's secure storage
/// (Android Keystore / iOS Keychain). Nothing is uploaded anywhere.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../core/fit.dart';
import '../core/tailor.dart';

const profileFields = <String, String>{
  'fullName': 'Full name',
  'city': 'City (shown on CV)',
  'email': 'Email for applications',
  'phone': 'Phone',
  'linkedin': 'LinkedIn URL',
  'github': 'GitHub URL',
  'portfolio': 'Portfolio / website',
  'noticePeriod': 'Notice period',
  'currentCtc': 'Current CTC',
  'expectedCtc': 'Expected CTC',
  'relocate': 'Open to relocate?',
  'workMode': 'Preferred work mode',
  'address': 'Address (forms only)',
  'dob': 'Date of birth (forms only)',
  'aadhaarLast4': 'Aadhaar, last 4 digits only (optional)',
  'panLast4': 'PAN, last 4 characters only (optional)',
};

const statuses = ['new', 'drafted', 'reviewed', 'applied', 'interview', 'offer', 'rejected', 'closed'];

class Job {
  String id, created, source, jd, title, company, location, applyTo, status, notes;
  FitResult? fit;
  Map<String, String>? drafts;
  List<Flag> flags;
  List<String> contacts;
  String? followUp, appliedOn;

  Job({
    required this.id,
    required this.created,
    required this.source,
    required this.jd,
    this.title = 'Job',
    this.company = '',
    this.location = '',
    this.applyTo = '',
    this.status = 'new',
    this.notes = '',
    this.fit,
    this.drafts,
    List<Flag>? flags,
    List<String>? contacts,
    this.followUp,
    this.appliedOn,
  })  : flags = flags ?? [],
        contacts = contacts ?? [];

  bool get followUpDue =>
      status == 'applied' && followUp != null && followUp!.compareTo(DateTime.now().toIso8601String().substring(0, 10)) <= 0;

  Map<String, dynamic> toJson() => {
        'id': id, 'created': created, 'source': source, 'jd': jd, 'title': title, 'company': company,
        'location': location, 'applyTo': applyTo, 'status': status, 'notes': notes, 'fit': fit?.toJson(),
        'drafts': drafts, 'flags': flags.map((f) => f.toJson()).toList(), 'contacts': contacts,
        'followUp': followUp, 'appliedOn': appliedOn,
      };

  factory Job.fromJson(Map<String, dynamic> j) => Job(
        id: j['id'] as String,
        created: j['created'] as String,
        source: j['source'] as String? ?? '',
        jd: j['jd'] as String? ?? '',
        title: j['title'] as String? ?? 'Job',
        company: j['company'] as String? ?? '',
        location: j['location'] as String? ?? '',
        applyTo: j['applyTo'] as String? ?? '',
        status: j['status'] as String? ?? 'new',
        notes: j['notes'] as String? ?? '',
        fit: j['fit'] == null ? null : FitResult.fromJson(Map<String, dynamic>.from(j['fit'] as Map)),
        drafts: j['drafts'] == null ? null : Map<String, String>.from(j['drafts'] as Map),
        flags: ((j['flags'] as List?) ?? []).map((e) => Flag.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        contacts: List<String>.from((j['contacts'] as List?) ?? const []),
        followUp: j['followUp'] as String?,
        appliedOn: j['appliedOn'] as String?,
      );
}

class AppState extends ChangeNotifier {
  static const _secure = FlutterSecureStorage(aOptions: AndroidOptions());
  static const _vaultKeyName = 'cvtailor_vault_key';
  static const _apiKeyName = 'cvtailor_claude_api_key';

  Map<String, String> profile = {};
  String masterCv = '';
  List<Job> jobs = [];
  Map<String, String> settings = {'model': 'claude-opus-5-5', 'effort': 'medium', 'engine': 'local'};

  /// 'local' = free on-phone model, 'claude' = your Claude API key, 'app' = your own Claude or ChatGPT app.
  String get engine => settings['engine'] ?? 'local';
  bool hasApiKey = false;
  bool loaded = false;

  late File _file;
  late enc.Key _key;

  bool get setupDone =>
      settings['onboarded'] == '1' && masterCv.trim().isNotEmpty && (profile['fullName'] ?? '').isNotEmpty;

  Future<void> load() async {
    final dir = await getApplicationSupportDirectory();
    _file = File('${dir.path}/vault.enc');
    var k = await _secure.read(key: _vaultKeyName);
    if (k == null) {
      k = enc.Key.fromSecureRandom(32).base64;
      await _secure.write(key: _vaultKeyName, value: k);
    }
    _key = enc.Key.fromBase64(k);
    hasApiKey = (await _secure.read(key: _apiKeyName) ?? '').isNotEmpty;
    if (await _file.exists()) {
      final bytes = await _file.readAsBytes();
      final iv = enc.IV(Uint8List.fromList(bytes.sublist(0, 12)));
      final plain = enc.Encrypter(enc.AES(_key, mode: enc.AESMode.gcm))
          .decrypt(enc.Encrypted(Uint8List.fromList(bytes.sublist(12))), iv: iv);
      final data = jsonDecode(plain) as Map<String, dynamic>;
      profile = Map<String, String>.from((data['profile'] as Map?) ?? {});
      masterCv = data['masterCv'] as String? ?? '';
      jobs = ((data['jobs'] as List?) ?? []).map((e) => Job.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      settings.addAll(Map<String, String>.from((data['settings'] as Map?) ?? {}));
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> save() async {
    final iv = enc.IV.fromSecureRandom(12);
    final plain = jsonEncode({
      'profile': profile,
      'masterCv': masterCv,
      'jobs': jobs.map((j) => j.toJson()).toList(),
      'settings': settings,
    });
    final encrypted = enc.Encrypter(enc.AES(_key, mode: enc.AESMode.gcm)).encrypt(plain, iv: iv);
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsBytes([...iv.bytes, ...encrypted.bytes], flush: true);
    await tmp.rename(_file.path);
    notifyListeners();
  }

  Future<String?> apiKey() => _secure.read(key: _apiKeyName);

  Future<void> setApiKey(String key) async {
    if (key.trim().isEmpty) {
      await _secure.delete(key: _apiKeyName);
    } else {
      await _secure.write(key: _apiKeyName, value: key.trim());
    }
    hasApiKey = key.trim().isNotEmpty;
    notifyListeners();
  }

  Future<void> setProfile(Map<String, String> p) async {
    final clean = {for (final e in p.entries) e.key: e.value.trim()};
    for (final k in ['aadhaarLast4', 'panLast4']) {
      final v = (clean[k] ?? '').replaceAll(RegExp(r'\s'), '');
      clean[k] = v.length > 4 ? v.substring(v.length - 4) : v; // only the last 4 are ever kept
    }
    profile = clean;
    await save();
  }

  Job? job(String id) {
    for (final j in jobs) {
      if (j.id == id) return j;
    }
    return null;
  }

  Future<void> deleteAll() async {
    profile = {};
    masterCv = '';
    jobs = [];
    await setApiKey('');
    await save();
  }
}

final app = AppState();
