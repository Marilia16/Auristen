import 'package:auristen/data/database.dart';
import 'package:auristen/data/models.dart';
import 'package:auristen/data/schema.dart';
import 'package:auristen/library/saf_library.dart';
import 'package:auristen/library/scan_utils.dart';
import 'package:auristen/library/scanner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// SAF stand-in: no Android APIs involved, just the file list and tag data.
class FakeSaf extends SafLibrary {
  FakeSaf(this.files);

  final List<SafFile> files;
  final List<String> readUris = [];
  final Set<String> failing = {};

  @override
  Stream<SafFile> walk(Uri root) async* {
    for (final file in files) {
      yield file;
    }
  }

  @override
  Future<ScannedTrack> readEntry(
    SafFile entry,
    int folderId, {
    Duration tagTimeout = const Duration(seconds: 20),
  }) async {
    readUris.add(entry.uri.toString());
    if (failing.contains(entry.uri.toString())) {
      throw const FormatException('arquivo ilegível');
    }
    return ScannedTrack(
      folderId: folderId,
      path: entry.uri.toString(),
      fileSize: entry.size,
      modifiedAt: entry.modifiedAt,
      format: extensionOf(entry.name),
      addedAt: 1,
      durationMs: 180000,
      title: p.basenameWithoutExtension(entry.name),
      artist: 'Artista',
      album: 'Álbum',
      genre: 'Rock',
    );
  }
}

SafFile safFile(String name, {int modified = 10, int size = 1000}) => SafFile(
  uri: Uri.parse(
    'content://com.android.externalstorage.documents/tree/'
    'primary%3AMusic/document/primary%3AMusic%2F$name',
  ),
  name: name,
  isDirectory: false,
  size: size,
  modifiedAt: modified,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  group('utilitários de varredura', () {
    test('reconhece extensões de áudio e ignora o resto', () {
      for (final name in [
        'a.mp3',
        'b.FLAC',
        'c.m4a',
        'd.ogg',
        'e.opus',
        'f.wav',
      ]) {
        expect(isAudioFileName(name), isTrue, reason: name);
      }
      for (final name in [
        'capa.jpg',
        'leiame.txt',
        'semextensao',
        'x.mp3.tmp',
      ]) {
        expect(isAudioFileName(name), isFalse, reason: name);
      }
    });

    test('título alternativo e extensão da capa', () {
      expect(fallbackTitle('/m/01 - Faixa.mp3'), '01 - Faixa');
      expect(coverExtensionFor('image/png'), 'png');
      expect(coverExtensionFor('image/jpeg'), 'jpg');
      expect(coverExtensionFor(null), 'jpg');
    });

    test('nome legível de pasta SAF', () {
      expect(
        safFolderLabel(
          'content://com.android.externalstorage.documents/tree/primary%3AMusic',
        ),
        'Music',
      );
      expect(
        safFolderLabel(
          'content://com.android.externalstorage.documents/tree/'
          'primary%3AMedia%2FMinhas%20M%C3%BAsicas',
        ),
        'Minhas Músicas',
      );
    });
  });

  group('varredura SAF', () {
    late AuristenDatabase db;
    late FakeSaf saf;
    late LibraryScanner scanner;
    late MusicFolder folder;

    setUp(() async {
      final raw = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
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
      saf = FakeSaf([
        safFile('a.mp3'),
        safFile('b.flac', modified: 20),
        safFile('capa.jpg'),
      ]);
      folder = MusicFolder(
        id: await db.addFolder(
          'content://com.android.externalstorage.documents/tree/primary%3AMusic',
        ),
        path: 'content://com.android.externalstorage.documents/tree/primary%3AMusic',
        addedAt: 1,
      );
      scanner = LibraryScanner(
        db,
        p.join('/tmp', 'covers_does_not_exist'),
        saf: saf,
      );
    });

    tearDown(() => db.close());

    test(
      'importa só áudio, salva progresso e torna as faixas tocáveis',
      () async {
        final progress = <ScanProgress>[];
        await scanner.scanSafFolder(folder, onProgress: progress.add);

        final tracks = await db.tracks();
        expect(tracks.length, 2);
        expect(
          tracks.every((track) => track.path.startsWith('content://')),
          isTrue,
        );
        expect(
          tracks
              .map((track) => track.playbackUri)
              .every((uri) => uri.startsWith('content://')),
          isTrue,
        );
        expect(progress.last.done, isTrue);
        expect(progress.last.added, 2);
        expect(progress.last.errors, 0);
        expect((await db.folders()).single.lastScanAt, isNotNull);
      },
    );

    test('reescaneamento relê só arquivos alterados', () async {
      await scanner.scanSafFolder(folder);
      saf.readUris.clear();
      await scanner.scanSafFolder(folder);
      expect(saf.readUris, isEmpty, reason: 'modified_at igual, nada a fazer');

      saf.files[0] = safFile('a.mp3', modified: 99);
      final progress = <ScanProgress>[];
      await scanner.scanSafFolder(folder, onProgress: progress.add);
      expect(saf.readUris.length, 1);
      expect(progress.last.updated, 1);
      expect(progress.last.skipped, 1);
    });

    test(
      'arquivo removido ou ilegível não apaga o histórico nem derruba o scan',
      () async {
        await scanner.scanSafFolder(folder);
        final before = await db.tracks();
        expect(before.length, 2);

        final failing = before.firstWhere(
          (track) => track.path.contains('a.mp3'),
        );
        saf.failing.add(failing.path);
        // O arquivo mudou (por isso é relido) e a leitura de tags falha.
        saf.files
          ..removeWhere((file) => file.name == 'b.flac')
          ..removeWhere((file) => file.name == 'a.mp3')
          ..add(safFile('a.mp3', modified: 77));
        final progress = <ScanProgress>[];
        await scanner.scanSafFolder(folder, onProgress: progress.add);

        final all = await db.tracks(includeMissing: true);
        expect(all.length, 2, reason: 'registros continuam no banco');
        expect(all.where((track) => !track.isMissing).length, 1);
        expect(progress.last.errors, 1);
        expect(progress.last.done, isTrue);
      },
    );
  });
}
