/// Keeps personal identifiers out of anything sent to an AI model.
/// The app adds your contact line and signature back itself, on the device.
const privateFields = ['phone', 'email', 'address', 'dob', 'currentCtc', 'expectedCtc'];

final List<MapEntry<String, RegExp>> _patterns = [
  MapEntry('[ID NUMBER]', RegExp(r'\b\d{4}[ -]?\d{4}[ -]?\d{4}\b')), // Aadhaar
  MapEntry('[ID NUMBER]', RegExp(r'\b[A-Z]{5}\d{4}[A-Z]\b')), // PAN
  MapEntry('[ID NUMBER]', RegExp(r'\b[A-PR-WY][1-9]\d\s?\d{4}[1-9]\b')), // Indian passport
  MapEntry('[EMAIL]', RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+')),
  MapEntry('[PHONE]', RegExp(r'(?<!\w)\+\d{1,3}[\s-]?\d{2,5}[\s-]?\d{3,5}(?:[\s-]?\d{3,5})?(?!\w)')),
  MapEntry('[PHONE]', RegExp(r'(?<![\w.,])\d{5}[\s-]?\d{5}(?![\w.,])')),
  MapEntry('[PHONE]', RegExp(r'(?<!\w)\(?\d{3}\)?[\s-]\d{3}[\s-]\d{4}(?!\w)')),
  MapEntry('[DATE OF BIRTH]',
      RegExp(r'\b(?:d\.?o\.?b\.?|date of birth|born)\s*[:\-]?\s*[\w ,./-]{6,20}', caseSensitive: false)),
];

String redact(String text, Map<String, String> profile) {
  var out = text;
  for (final f in privateFields) {
    final v = (profile[f] ?? '').trim();
    if (v.length >= 4) {
      out = out.replaceAll(RegExp(RegExp.escape(v), caseSensitive: false), '[${f.toUpperCase()}]');
    }
  }
  for (final p in _patterns) {
    out = out.replaceAll(p.value, p.key);
  }
  return out;
}

List<String> leaks(String text, Map<String, String> profile) {
  final found = <String>[];
  for (final f in privateFields) {
    final v = (profile[f] ?? '').trim();
    if (v.length >= 4 && text.toLowerCase().contains(v.toLowerCase())) found.add(f);
  }
  for (final p in _patterns) {
    if (p.value.hasMatch(text)) found.add(p.key);
  }
  return found;
}
