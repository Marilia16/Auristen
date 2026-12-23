import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:auristen/data/database.dart';
import 'package:auristen/data/models.dart';
import 'package:auristen/data/schema.dart';
import 'package:auristen/library/scanner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// End-to-end check of the Linux import pipeline with real files.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory root;
  late Directory music;
  late AuristenDatabase db;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('auristen_scan_');
    music = Directory(p.join(root.path, 'musicas'))
      ..createSync(recursive: true);
    final raw = await databaseFactoryFfi.openDatabase(
      p.join(root.path, 'test.db'),
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: (d, _) async {
          for (final statement in schemaStatements) {
            await d.execute(statement);
          }
        },
      ),
    );
    db = AuristenDatabase.forTesting(raw);
  });

  tearDown(() async {
    await db.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test(
    'varre pastas, salva aos poucos e sobrevive a arquivo inválido',
    () async {
      File(p.join(music.path, 'tom.wav')).writeAsBytesSync(_wav(seconds: 1));
      Directory(p.join(music.path, 'sub')).createSync();
      File(p.join(music.path, 'sub', 'outra.wav'))
          .writeAsBytesSync(_wav(seconds: 1));
      File(p.join(music.path, 'quebrada.mp3'))
          .writeAsBytesSync([1, 2, 3, 4, 5]);
      File(p.join(music.path, 'leiame.txt')).writeAsStringSync('não é áudio');

      final folderId = await db.addFolder(music.path);
      final folder = (await db.folders()).single;
      expect(folder.id, folderId);

      final scanner = LibraryScanner(db, p.join(root.path, 'covers'));
      final progress = <ScanProgress>[];
      await scanner.scanFolder(folder, onProgress: progress.add);

      final tracks = await db.tracks();
      expect(
        tracks.length,
        3,
        reason: 'dois wav válidos + mp3 corrompido indexado',
      );
      final wav = tracks.firstWhere((track) => track.path.endsWith('tom.wav'));
      expect(wav.title, 'tom', reason: 'sem tag usa o nome do arquivo');
      expect(wav.displayArtist, 'Desconhecido');
      expect(wav.format, 'wav');
      expect(wav.durationMs, greaterThan(900));

      // Progresso relatado e contagem coerente.
      expect(
        progress.any((entry) => entry.filesFound == 3),
        isTrue,
        reason: '.txt é ignorado',
      );
      expect(progress.last.done, isTrue);
      expect(progress.last.filesFound, 3);
      expect(progress.last.processed, 3);

      // Nada é escrito na pasta do usuário.
      expect(Directory(p.join(music.path, 'covers')).existsSync(), isFalse);

      // Segundo scan não relê arquivos inalterados.
      final second = <ScanProgress>[];
      await scanner.scanFolder(folder, onProgress: second.add);
      expect(second.last.skipped, 3);
      expect(second.last.updated, 0);

      // Arquivo removido vira is_missing, sem apagar o registro.
      File(p.join(music.path, 'tom.wav')).deleteSync();
      final third = <ScanProgress>[];
      await scanner.scanFolder(folder, onProgress: third.add);
      final visible = await db.tracks();
      expect(
        visible.length,
        2,
        reason: 'as duas faixas restantes continuam visíveis',
      );
      expect(visible.any((track) => track.path.endsWith('tom.wav')), isFalse);
      final all = await db.tracks(includeMissing: true);
      expect(all.length, 3);
      expect(
        all.where((track) => track.isMissing).single.path,
        endsWith('tom.wav'),
      );

      // Remover a pasta limpa só o banco.
      await db.removeFolder(folder.id);
      expect(await db.tracks(includeMissing: true), isEmpty);
      expect(Directory(music.path).existsSync(), isTrue);
    },
  );
}

Uint8List _wav({int seconds = 1, int sampleRate = 8000}) {
  final samples = sampleRate * seconds;
  final data = ByteData(44 + samples * 2);
  void ascii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      data.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, 36 + samples * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  data.setUint32(40, samples * 2, Endian.little);
  for (var i = 0; i < samples; i++) {
    final value = (sin(2 * pi * 440 * i / sampleRate) * 8000).round();
    data.setInt16(44 + i * 2, value, Endian.little);
  }
  return data.buffer.asUint8List();
}
