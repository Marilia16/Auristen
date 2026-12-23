import 'dart:io';

import 'package:auristen/data/database.dart';
import 'package:auristen/data/models.dart';
import 'package:auristen/data/schema.dart';
import 'package:auristen/library/scanner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Regression test for the crash reported with a folder named "100% Música".
///
/// `MusicFolder.displayName` percent-decoded a plain filesystem path and threw
/// "Illegal percent encoding in URI". That exception aborted the scan and also
/// broke the settings page (it builds the same name), so the app looked frozen
/// on "Varrendo biblioteca...". Local paths must be used verbatim; only SAF
/// URIs are decoded, and a malformed URI falls back to the raw text.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory root;
  late AuristenDatabase db;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('auristen_pct_');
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

  group('nome de pasta', () {
    test('caminho local com % não é decodificado nem derruba o app', () {
      final folder = MusicFolder(
        id: 1,
        path: '/home/mariliag/Músicas/100% Música',
        addedAt: 0,
      );
      expect(folder.displayName, '100% Música');
      expect(folder.isSaf, isFalse);
    });

    test('URI SAF é decodificada e URI quebrada não lança', () {
      final saf = MusicFolder(
        id: 2,
        path:
            'content://com.android.externalstorage.documents/tree/'
            'primary%3AMusic',
        addedAt: 0,
      );
      expect(saf.isSaf, isTrue);
      expect(saf.displayName, 'Music');

      final malformed = MusicFolder(
        id: 3,
        path: 'content://com.android.externalstorage.documents/tree/100%zz',
        addedAt: 0,
      );
      expect(() => malformed.displayName, returnsNormally);
      expect(malformed.displayName, contains('100%zz'));
    });

    test('pasta com barra no final mostra o último segmento', () {
      expect(
        MusicFolder(id: 4, path: '/m/Música/', addedAt: 0).displayName,
        'Música',
      );
    });
  });

  test('varredura indexa pasta com % no caminho e não falha', () async {
    final music = Directory(p.join(root.path, '50% acústico'))..createSync();
    final folderId = await db.addFolder(music.path);
    File(p.join(music.path, 'faixa.wav')).writeAsBytesSync(_wav());

    final scanner = LibraryScanner(db, p.join(root.path, 'covers'));
    final messages = <String>[];
    await scanner.scanAll(onProgress: (entry) => messages.add(entry.label));

    final tracks = await db.tracks();
    expect(tracks.length, 1);
    expect(tracks.single.folderId, folderId);
    expect(tracks.single.title, 'faixa');
    expect(
      messages.any((text) => text.contains('Não foi possível varrer')),
      isFalse,
      reason: 'o % no caminho não pode interromper a varredura',
    );
  });
}

/// 0,5 s de silêncio em PCM 8 kHz: áudio real, escrito no próprio teste.
List<int> _wav() {
  const sampleRate = 8000;
  const samples = 4000;
  final data = <int>[];
  for (var i = 0; i < samples; i++) {
    final value = (i % 20 < 10) ? 4000 : -4000;
    data
      ..add(value & 0xFF)
      ..add((value >> 8) & 0xFF);
  }
  final byteRate = sampleRate * 2;
  return <int>[
    ...'RIFF'.codeUnits,
    36 + data.length,
    0,
    0,
    0,
    ...'WAVEfmt '.codeUnits,
    16,
    0,
    0,
    0,
    1,
    0,
    1,
    0,
    ..._le32(sampleRate),
    ..._le32(byteRate),
    2,
    0,
    16,
    0,
    ...'data'.codeUnits,
    ..._le32(data.length),
    ...data,
  ];
}

List<int> _le32(int value) => [
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];
