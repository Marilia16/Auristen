/// LRC parsing (synced lyrics). Pure Dart so it can be unit tested.
library;

class LrcLine {
  const LrcLine({required this.time, required this.text});

  final Duration time;
  final String text;
}

class LrcDocument {
  const LrcDocument({required this.lines, this.offset = Duration.zero});

  final List<LrcLine> lines;

  /// `[offset:...]` in milliseconds: positive means the lyrics come earlier.
  final Duration offset;

  static final _timeTag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
  static final _offsetTag = RegExp(r'\[offset:\s*([+-]?\d+)\s*\]', caseSensitive: false);

  /// Returns `null` when the text has fewer than two timestamped lines, which
  /// means it is plain text, not synced lyrics.
  static LrcDocument? tryParse(String content) {
    final lines = <LrcLine>[];
    var offset = Duration.zero;

    for (final rawLine in content.split(RegExp(r'\r?\n'))) {
      final offsetMatch = _offsetTag.firstMatch(rawLine);
      if (offsetMatch != null) {
        offset = Duration(milliseconds: int.tryParse(offsetMatch.group(1)!) ?? 0);
        continue;
      }
      final matches = _timeTag.allMatches(rawLine).toList();
      if (matches.isEmpty) continue;

      final text = rawLine.substring(matches.last.end).trim();
      for (final match in matches) {
        final minutes = int.parse(match.group(1)!);
        final seconds = int.parse(match.group(2)!);
        final fractionText = match.group(3) ?? '0';
        final fraction = int.parse(fractionText.padRight(3, '0').substring(0, 3));
        lines.add(LrcLine(
          time: Duration(minutes: minutes, seconds: seconds, milliseconds: fraction),
          text: text,
        ));
      }
    }

    if (lines.length < 2) return null;
    lines.sort((a, b) => a.time.compareTo(b.time));
    return LrcDocument(lines: lines, offset: offset);
  }

  bool get isEmpty => lines.isEmpty;

  /// Index of the line that should be highlighted at [position].
  int indexAt(Duration position) {
    if (lines.isEmpty) return -1;
    final adjusted = position + offset;
    var current = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].time <= adjusted) {
        current = i;
      } else {
        break;
      }
    }
    return current;
  }
}

/// Lyrics that cannot be synced (plain text) still get normalised for display.
String normalisePlainLyrics(String content) =>
    content.replaceAll('\r\n', '\n').trim();
