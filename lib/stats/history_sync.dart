import 'dart:convert';

/// Troca manual do histórico de audição (a base da retrospectiva) entre
/// aparelhos, por meio de um arquivo .json. Esta parte é só formato e regras;
/// ler/gravar arquivos e o banco ficam em outros lugares.
///
/// O histórico guarda uma cópia do título, artista, álbum e gênero de cada
/// ouvida, então não depende dos arquivos nem dos caminhos de cada aparelho.

/// Valor de `kind` que identifica um arquivo de histórico do Auristen.
const String historyFileKind = 'auristen-historico';

/// Versão do formato. Só sobe se o formato mudar de um jeito incompatível.
const int historyFormatVersion = 1;

/// Colunas de `play_history` que viajam no arquivo (sem o `id` e sem o
/// `track_id`, que só fazem sentido dentro de cada banco).
const List<String> historyColumns = [
  'started_at',
  'day',
  'listened_ms',
  'counted',
  'title',
  'artist',
  'album',
  'genre',
  'duration_ms',
];

final RegExp _dayPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Nome do arquivo exportado, por exemplo
/// `auristen-historico-celular-2026-12-17.json`.
String historyFileName({required String device, required DateTime now}) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '$historyFileKind-$device-${now.year}-${two(now.month)}-${two(now.day)}.json';
}

/// Se [name] parece um arquivo de histórico (para ler uma pasta inteira).
bool looksLikeHistoryFile(String name) =>
    name.startsWith(historyFileKind) && name.toLowerCase().endsWith('.json');

/// Monta o texto JSON do arquivo a partir das linhas de `play_history`.
String encodeHistory(
  List<Map<String, Object?>> rows, {
  required String device,
  required String appVersion,
  required DateTime now,
}) {
  return jsonEncode({
    'app': 'Auristen',
    'kind': historyFileKind,
    'format': historyFormatVersion,
    'app_version': appVersion,
    'device': device,
    'exported_at': now.toUtc().toIso8601String(),
    'count': rows.length,
    'history': [
      for (final row in rows) {for (final key in historyColumns) key: row[key]},
    ],
  });
}

/// Resultado de [parseHistory]: linhas válidas e quantas foram ignoradas.
class ParsedHistory {
  const ParsedHistory(this.rows, this.skipped);

  final List<Map<String, Object?>> rows;
  final int skipped;
}

/// Lê o texto de um arquivo de histórico. Lança [FormatException] com uma
/// mensagem em português quando o arquivo não serve. Linhas com dados
/// inválidos são ignoradas (e contadas em [ParsedHistory.skipped]) em vez de
/// derrubar a importação inteira.
ParsedHistory parseHistory(String text) {
  final Object? data;
  try {
    data = jsonDecode(text);
  } on FormatException {
    throw const FormatException('o arquivo não é um JSON válido');
  }
  if (data is! Map || data['kind'] != historyFileKind) {
    throw const FormatException('não é um histórico do Auristen');
  }
  final format = data['format'];
  if (format is! int || format < 1) {
    throw const FormatException('formato do histórico desconhecido');
  }
  if (format > historyFormatVersion) {
    throw const FormatException(
      'foi criado por uma versão mais nova do Auristen; atualize o app',
    );
  }
  final list = data['history'];
  if (list is! List) {
    throw const FormatException('o arquivo não tem a lista de histórico');
  }

  final rows = <Map<String, Object?>>[];
  var skipped = 0;
  for (final item in list) {
    final row = _cleanRow(item);
    if (row == null) {
      skipped++;
    } else {
      rows.add(row);
    }
  }
  return ParsedHistory(rows, skipped);
}

Map<String, Object?>? _cleanRow(Object? item) {
  if (item is! Map) return null;
  final startedAt = item['started_at'];
  final day = item['day'];
  final listenedMs = item['listened_ms'];
  if (startedAt is! num || startedAt <= 0) return null;
  if (day is! String || !_dayPattern.hasMatch(day)) return null;
  if (listenedMs is! num || listenedMs < 0) return null;

  final counted = item['counted'];
  final durationMs = item['duration_ms'];
  return {
    'started_at': startedAt.toInt(),
    'day': day,
    'listened_ms': listenedMs.toInt(),
    'counted': (counted == true || counted == 1) ? 1 : 0,
    'title': _text(item['title']),
    'artist': _text(item['artist']),
    'album': _text(item['album']),
    'genre': _text(item['genre']),
    'duration_ms': durationMs is num && durationMs >= 0
        ? durationMs.toInt()
        : null,
  };
}

String? _text(Object? value) => value is String ? value : null;

/// Chave para saber se uma ouvida já existe: o momento em que começou, o que
/// era e quanto foi ouvido. A mesma ouvida importada duas vezes cai na mesma
/// chave; ouvidas diferentes (mesmo no mesmo dia) não se confundem.
String historyKey(Map<String, Object?> row) {
  int number(Object? value) => value is num ? value.toInt() : 0;
  return '${number(row['started_at'])}|${row['title'] ?? ''}|'
      '${row['artist'] ?? ''}|${number(row['listened_ms'])}';
}

/// Quantas linhas entraram e quantas já existiam em uma importação.
class HistoryImportResult {
  const HistoryImportResult({required this.added, required this.duplicates});

  final int added;
  final int duplicates;
}
