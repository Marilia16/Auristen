/// Alphabetical ordering that behaves like a music app in Portuguese.
///
/// SQLite's `COLLATE NOCASE` only folds ASCII case: "Água" would sort after
/// "Zebra" and "abençoada" after "Banda". This module folds accents and case
/// to a plain A-Z key so the list reads naturally, and falls back to the
/// original text to keep equal keys stable.
library;

/// Accented Latin letters mapped to their base letter.
const Map<String, String> _folded = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'ă': 'a',
  'ą': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ĕ': 'e',
  'ė': 'e',
  'ę': 'e',
  'ě': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ī': 'i',
  'ĭ': 'i',
  'į': 'i',
  'ı': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'ō': 'o',
  'ŏ': 'o',
  'ő': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ū': 'u',
  'ŭ': 'u',
  'ů': 'u',
  'ű': 'u',
  'ų': 'u',
  'ç': 'c',
  'ć': 'c',
  'č': 'c',
  'ĉ': 'c',
  'ċ': 'c',
  'ñ': 'n',
  'ń': 'n',
  'ň': 'n',
  'ý': 'y',
  'ÿ': 'y',
  'š': 's',
  'ś': 's',
  'ş': 's',
  'ž': 'z',
  'ź': 'z',
  'ż': 'z',
  'ř': 'r',
  'ŕ': 'r',
  'ď': 'd',
  'đ': 'd',
  'ť': 't',
  'ţ': 't',
  'ğ': 'g',
  'ĝ': 'g',
  'ł': 'l',
  'ĺ': 'l',
  'ľ': 'l',
  'æ': 'ae',
  'œ': 'oe',
  'ß': 'ss',
};

/// Sort key: lower case, accents removed, punctuation and emoji dropped.
String alphabeticalKey(String text) {
  final buffer = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    final base = _folded[char] ?? char;
    for (final unit in base.codeUnits) {
      final isDigit = unit >= 0x30 && unit <= 0x39;
      final isLetter = unit >= 0x61 && unit <= 0x7A;
      if (isDigit || isLetter) buffer.writeCharCode(unit);
    }
  }
  return buffer.toString();
}

/// Orders two titles alphabetically, ignoring accents and case.
///
/// Titles that fold to the same key ("Coração" / "Coracao") keep a stable
/// order thanks to the tie-breaker on the raw text.
int compareAlphabetically(String a, String b) {
  final byKey = alphabeticalKey(a).compareTo(alphabeticalKey(b));
  if (byKey != 0) return byKey;
  return a.toLowerCase().compareTo(b.toLowerCase());
}
