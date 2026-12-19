/// How many years of experience a job post asks for.
final List<RegExp> _years = [
  r'(\d{1,2})\s*\+\s*(?:years?|yrs?)',
  r'(\d{1,2})\s*(?:-|–|to)\s*\d{1,2}\s*(?:years?|yrs?)',
  r'(?:minimum|min\.?|at least|atleast)\s*(?:of\s*)?(\d{1,2})\s*(?:years?|yrs?)',
  r'(\d{1,2})\s*(?:years?|yrs?)\s*(?:or more|and above|plus|of (?:relevant |hands-on |professional |total )?(?:it |work )?experience|experience)',
].map((p) => RegExp(p, caseSensitive: false)).toList();

final RegExp _fresher = RegExp(
    r'\bfreshers?\b|no (prior )?experience (is )?required|recent graduates?|new grad|campus hire|0\s*(?:-|–|to)\s*1\s*years?',
    caseSensitive: false);

int? yearsRequired(String title, String text) {
  final blob = '$title. $text';
  final found = <int>[];
  for (final rx in _years) {
    for (final m in rx.allMatches(blob)) {
      final n = int.tryParse(m.group(1) ?? '');
      if (n != null && n <= 25) found.add(n);
    }
  }
  if (found.isNotEmpty) return found.reduce((a, b) => a < b ? a : b);
  if (_fresher.hasMatch(blob) ||
      RegExp(r'\b(intern|internship|trainee|graduate|fresher)\b', caseSensitive: false).hasMatch(title)) {
    return 0;
  }
  return null;
}
