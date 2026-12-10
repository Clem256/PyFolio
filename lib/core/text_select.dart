import 'dart:math' as math;
import 'dart:ui';

/// Sélection de texte dans une page : mot sous le doigt, phrase qui l'entoure.
/// Fonctions pures (sans widget) pour pouvoir les tester.

final RegExp _wordChar = RegExp(r"[\p{L}\p{N}'’_]", unicode: true);

bool isWordChar(String ch) => ch.isNotEmpty && _wordChar.hasMatch(ch);

bool _inWord(String t, int k) {
  if (k < 0 || k >= t.length) return false;
  if (isWordChar(t[k])) return true;
  // Trait d'union entre deux lettres : « well-known » reste un seul mot.
  return t[k] == '-' && k > 0 && k + 1 < t.length && isWordChar(t[k - 1]) && isWordChar(t[k + 1]);
}

/// Bornes [début, fin[ du mot contenant l'index `i`, ou null si ce n'est pas un mot.
(int, int)? wordRangeAt(String text, int i) {
  if (!_inWord(text, i)) return null;
  var a = i, b = i + 1;
  while (_inWord(text, a - 1)) {
    a--;
  }
  while (_inWord(text, b)) {
    b++;
  }
  bool quote(String c) => c == "'" || c == '’';
  while (a < b && quote(text[a])) {
    a++;
  }
  while (b > a && quote(text[b - 1])) {
    b--;
  }
  return a < b ? (a, b) : null;
}

/// Index du caractère le plus proche de `p` (rectangles en coordonnées du widget),
/// ou null si rien n'est à moins de `maxDist` pixels.
int? nearestChar(List<Rect> rects, Offset p, {double maxDist = 30}) {
  var best = -1;
  var bd = double.infinity;
  for (var i = 0; i < rects.length; i++) {
    final r = rects[i];
    if (r.isEmpty) continue;
    final dx = math.max(math.max(r.left - p.dx, 0.0), p.dx - r.right);
    final dy = math.max(math.max(r.top - p.dy, 0.0), p.dy - r.bottom);
    final d = dx * dx + dy * dy;
    if (d < bd) {
      bd = d;
      best = i;
      if (d == 0) break;
    }
  }
  return best >= 0 && bd <= maxDist * maxDist ? best : null;
}

/// Recolle les mots coupés en fin de ligne et remplace les retours à la ligne par des espaces.
String normalizeText(String s) {
  return s
      .replaceAll(RegExp(r'(?<=\p{L})-\r?\n(?=\p{L})', unicode: true), '')
      .replaceAll(RegExp(r'\s+'), ' ');
}

const _abbreviations = {
  'mr', 'mrs', 'ms', 'dr', 'prof', 'st', 'vs', 'etc', 'fig', 'no', 'jr', 'sr', 'inc', 'ltd', 'co', 'eg', 'ie',
};

bool _isSpace(String c) => c == ' ' || c == '\n' || c == '\r' || c == '\t';

bool _isSentenceEnd(String t, int i) {
  final c = t[i];
  if (c != '.' && c != '!' && c != '?' && c != '…') return false;
  if (i + 1 < t.length) {
    final n = t[i + 1];
    if (!_isSpace(n) && n != '"' && n != '”' && n != '’' && n != ')') return false; // « 3.5 », « e.g.x »
  }
  if (c == '.') {
    var j = i - 1;
    while (j >= 0 && isWordChar(t[j])) {
      j--;
    }
    final w = t.substring(j + 1, i).toLowerCase();
    if (w.length == 1 || _abbreviations.contains(w)) return false; // « Dr. », « J. »
  }
  return true;
}

/// Ce que l'on envoie au traducteur : la sélection et sa phrase.
class SelectionContext {
  const SelectionContext({required this.selection, required this.before, required this.after});

  final String selection;
  final String before;
  final String after;

  String get plain => '$before$selection$after';

  /// La sélection entre crochets : le traducteur la garde en général, ce qui permet
  /// de retrouver sa traduction dans la phrase traduite (donc « en contexte »).
  String get marked => '$before[$selection]$after';

  bool get coversSentence => before.trim().isEmpty && RegExp(r'^[\s.!?…"”’)\]]*$').hasMatch(after);
}

/// Construit la sélection [a, b[ de `text` et la phrase qui l'entoure (500 caractères max de chaque côté).
SelectionContext buildContext(String text, int a, int b) {
  a = math.max(0, math.min(a, text.length));
  b = math.max(a, math.min(b, text.length));
  final lo = math.max(0, a - 500);
  var s = lo;
  for (var k = a - 1; k >= lo; k--) {
    if (_isSentenceEnd(text, k) || (k > 0 && text[k] == '\n' && text[k - 1] == '\n')) {
      s = k + 1;
      break;
    }
  }
  var e = math.min(text.length, b + 500);
  for (var k = b; k < e; k++) {
    if (_isSentenceEnd(text, k)) {
      e = k + 1;
      break;
    }
  }
  return SelectionContext(
    selection: normalizeText(text.substring(a, b)).trim(),
    before: normalizeText(text.substring(s, a)).trimLeft(),
    after: normalizeText(text.substring(b, e)).trimRight(),
  );
}
