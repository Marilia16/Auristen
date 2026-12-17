import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_storage/shared_storage.dart' as saf;

import '../core/app_info.dart';
import '../data/database.dart';
import 'history_sync.dart';

/// Exportar e importar o histórico (a base da retrospectiva) para somar o que
/// foi ouvido em outro aparelho. Sem internet: é só um arquivo .json que você
/// leva de um aparelho para o outro do jeito que preferir.
///
/// Android: o seletor de arquivos do sistema (importar) e o seletor de pastas
/// (exportar, com permissão de escrita só desta vez). Linux: caminho digitado,
/// como na adição de pastas de música.

String _plural(int count, String one, String many) =>
    '$count ${count == 1 ? one : many}';

void _say(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _tell(BuildContext context, String title, String message) async {
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Ok'),
        ),
      ],
    ),
  );
}

Future<String?> _askPath(
  BuildContext context, {
  required String title,
  required String message,
  required String hint,
  required String initial,
  required String action,
}) async {
  final controller = TextEditingController(text: initial);
  final value = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              hintText: hint,
            ),
            onSubmitted: (value) => Navigator.pop(context, value.trim()),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: Text(action),
        ),
      ],
    ),
  );
  if (value == null || value.isEmpty) return null;
  return value;
}

String _home() => Platform.environment['HOME'] ?? '';

/// Salva todo o histórico em um arquivo `auristen-historico-...json`.
Future<void> exportHistoryFlow(BuildContext context, AuristenDatabase db) async {
  final rows = await db.historyRows();
  if (!context.mounted) return;
  if (rows.isEmpty) {
    _say(context, 'Ainda não há histórico para exportar. Ouça algumas músicas.');
    return;
  }

  final now = DateTime.now();
  final device = Platform.isAndroid ? 'celular' : 'computador';
  final name = historyFileName(device: device, now: now);
  final text = encodeHistory(
    rows,
    device: device,
    appVersion: appVersion,
    now: now,
  );

  try {
    String where;
    if (Platform.isAndroid) {
      final folder = await saf.openDocumentTree(
        grantWritePermission: true,
        persistablePermission: false,
      );
      if (folder == null) return; // cancelou
      final created = await saf.createFileAsBytes(
        folder,
        mimeType: 'application/json',
        displayName: name,
        bytes: Uint8List.fromList(utf8.encode(text)),
      );
      if (created == null) {
        _say(context, 'Não foi possível criar o arquivo nessa pasta.');
        return;
      }
      where = 'na pasta que você escolheu';
    } else {
      final folder = await _askPath(
        context,
        title: 'Exportar histórico',
        message: 'Pasta deste computador onde o arquivo será salvo:',
        hint: '/home/usuario/Documentos',
        initial: _home(),
        action: 'Exportar',
      );
      if (folder == null) return;
      if (!await Directory(folder).exists()) {
        _say(context, 'Pasta não encontrada: $folder');
        return;
      }
      final file = File(p.join(folder, name));
      await file.writeAsString(text, flush: true);
      where = 'em ${file.path}';
    }
    await _tell(
      context,
      'Histórico exportado',
      '${_plural(rows.length, 'ouvida salva', 'ouvidas salvas')} $where.\n\n'
          'Arquivo: $name\n\n'
          'Leve esse arquivo para o outro aparelho e use "Importar histórico".',
    );
  } catch (error) {
    _say(context, 'Não foi possível salvar o arquivo: $error');
  }
}

class _Source {
  const _Source(this.name, this.text);

  final String name;
  final String text;
}

/// Lê arquivos de histórico de outro aparelho e soma ao histórico daqui,
/// sem duplicar o que já existe.
Future<void> importHistoryFlow(BuildContext context, AuristenDatabase db) async {
  final sources = <_Source>[];
  try {
    if (Platform.isAndroid) {
      final uris = await saf.openDocument(
        mimeType: '*/*',
        multiple: true,
        grantWritePermission: false,
        persistablePermission: false,
      );
      if (uris == null || uris.isEmpty) return; // cancelou
      for (final uri in uris) {
        final bytes = await saf.getDocumentContent(uri);
        final last = uri.pathSegments.isEmpty ? 'arquivo' : uri.pathSegments.last;
        final name = last.split('/').last;
        if (bytes == null || bytes.isEmpty) {
          sources.add(_Source(name, ''));
        } else {
          sources.add(_Source(name, utf8.decode(bytes, allowMalformed: true)));
        }
      }
    } else {
      final path = await _askPath(
        context,
        title: 'Importar histórico',
        message:
            'Caminho do arquivo .json do outro aparelho, ou de uma pasta com '
            'arquivos auristen-historico-*.json:',
        hint: '/home/usuario/auristen-historico-celular-2026-12-17.json',
        initial: _home(),
        action: 'Importar',
      );
      if (path == null) return;
      final type = await FileSystemEntity.type(path);
      if (type == FileSystemEntityType.file) {
        sources.add(_Source(p.basename(path), await File(path).readAsString()));
      } else if (type == FileSystemEntityType.directory) {
        await for (final entity in Directory(path).list()) {
          if (entity is File && looksLikeHistoryFile(p.basename(entity.path))) {
            sources.add(
              _Source(p.basename(entity.path), await entity.readAsString()),
            );
          }
        }
      } else {
        _say(context, 'Não encontrei: $path');
        return;
      }
      if (sources.isEmpty) {
        await _tell(
          context,
          'Nada para importar',
          'Não achei arquivos auristen-historico-*.json nessa pasta.',
        );
        return;
      }
    }
  } catch (error) {
    _say(context, 'Não foi possível ler o arquivo: $error');
    return;
  }

  var files = 0;
  var added = 0;
  var duplicates = 0;
  var skipped = 0;
  final problems = <String>[];
  for (final source in sources) {
    try {
      final parsed = parseHistory(source.text);
      final result = await db.importHistory(parsed.rows);
      files++;
      added += result.added;
      duplicates += result.duplicates;
      skipped += parsed.skipped;
    } on FormatException catch (error) {
      problems.add('${source.name}: ${error.message}');
    } catch (error) {
      problems.add('${source.name}: não foi possível salvar ($error)');
    }
  }

  final lines = <String>[];
  if (files > 0) {
    lines.add(
      'Entraram ${_plural(added, 'ouvida nova', 'ouvidas novas')} '
      'de ${_plural(files, 'arquivo', 'arquivos')}.',
    );
    if (duplicates > 0) {
      lines.add(
        '${_plural(duplicates, 'já estava', 'já estavam')} neste aparelho '
        '(não foi duplicado).',
      );
    }
    if (skipped > 0) {
      lines.add(
        '${_plural(skipped, 'linha inválida foi ignorada', 'linhas inválidas foram ignoradas')}.',
      );
    }
    lines.add('A retrospectiva já usa esses dados.');
  }
  if (problems.isNotEmpty) {
    lines.add(
      '${files > 0 ? '\n' : ''}Ignorado:\n${problems.join('\n')}',
    );
  }
  await _tell(
    context,
    files > 0 ? 'Histórico importado' : 'Nada importado',
    lines.join('\n'),
  );
}
