import 'package:auristen/data/database.dart';
import 'package:auristen/data/models.dart';
import 'package:auristen/data/schema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late AuristenDatabase db;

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
  });

  tearDown(() => db.close());

  int now() => DateTime.now().millisecondsSinceEpoch;

  group('biblioteca', () {
    test('pastas e músicas são indexadas e favoritadas', () async {
      final folderId = await db.addFolder('/tmp/musicas');
      expect((await db.folders()).single.path, '/tmp/musicas');

      final id = await db.upsertScannedTrack(
        ScannedTrack(
          folderId: folderId,
          path: '/tmp/musicas/faixa.mp3',
          fileSize: 100,
          modifiedAt: 1234,
          format: 'mp3',
          addedAt: now(),
          durationMs: 200000,
          title: null,
          artist: null,
        ),
      );

      final track = (await db.tracks()).single;
      expect(track.displayTitle, unknownLabel);
      expect(track.displayArtist, unknownLabel);
      expect(track.isFavorite, isFalse);

      await db.setFavorite(id, true);
      expect((await db.tracks(favoritesOnly: true)).single.id, id);
      expect((await db.tracks()).single.id, id);
      await db.setFavorite(id, false);
      expect(await db.tracks(favoritesOnly: true), isEmpty);
    });

    test('reescaneamento preserva ids e marca arquivos sumidos', () async {
      final folderId = await db.addFolder('/tmp/musicas');
      final scanned = ScannedTrack(
        folderId: folderId,
        path: '/tmp/musicas/a.mp3',
        fileSize: 1,
        modifiedAt: 10,
        format: 'mp3',
        addedAt: now(),
        title: 'A',
      );
      final id = await db.upsertScannedTrack(scanned);
      final again = await db.upsertScannedTrack(scanned);
      expect(again, id);
      expect((await db.indexedFiles(folderId))['/tmp/musicas/a.mp3'], 10);

      await db.setMissing(['/tmp/musicas/a.mp3'], missing: true);
      expect(await db.tracks(), isEmpty);
      expect((await db.tracks(includeMissing: true)).single.isMissing, isTrue);
    });

    test(
      'remover pasta não apaga arquivos do disco e limpa só o banco',
      () async {
        final folderId = await db.addFolder('/tmp/musicas');
        await db.upsertScannedTrack(
          ScannedTrack(
            folderId: folderId,
            path: '/tmp/musicas/b.mp3',
            fileSize: 1,
            modifiedAt: 1,
            format: 'mp3',
            addedAt: now(),
          ),
        );
        await db.removeFolder(folderId);
        expect(await db.folders(), isEmpty);
        expect(await db.tracks(includeMissing: true), isEmpty);
      },
    );
  });

  group('nome de pasta', () {
    test('caminho local com % não é decodificado nem derruba o app', () {
      final folder = MusicFolder(
        id: 1,
        path: '/home/mariliag/Músicas/Minha Playlist',
        addedAt: 0,
      );
      expect(folder.displayName, 'Minha Playlist');

      final percent = MusicFolder(
        id: 2,
        path: '/home/mariliag/Músicas/100% Música',
        addedAt: 0,
      );
      expect(percent.displayName, '100% Música');

      final broken = MusicFolder(id: 3, path: '/m/50%zz mix', addedAt: 0);
      expect(broken.displayName, '50%zz mix');
      expect(broken.isSaf, isFalse);
    });

    test('URI SAF é decodificada e mantém o nome legível', () {
      final folder = MusicFolder(
        id: 4,
        path:
            'content://com.android.externalstorage.documents/tree/'
            'primary%3AMusic/document/primary%3AMusic',
        addedAt: 0,
      );
      expect(folder.isSaf, isTrue);
      expect(folder.displayName, 'Music');

      final malformed = MusicFolder(
        id: 5,
        path: 'content://com.android.externalstorage.documents/tree/100%zz',
        addedAt: 0,
      );
      expect(malformed.displayName, contains('100%zz'));
    });

    test('pasta com barra no final mostra o último segmento', () {
      final folder = MusicFolder(id: 6, path: '/m/Música/', addedAt: 0);
      expect(folder.displayName, 'Música');
    });
  });

  group('playlists', () {
    test('adiciona, reordena e remove sem tocar na biblioteca', () async {
      final folderId = await db.addFolder('/tmp/musicas');
      final ids = <int>[];
      for (final name in ['a', 'b', 'c']) {
        ids.add(
          await db.upsertScannedTrack(
            ScannedTrack(
              folderId: folderId,
              path: '/tmp/musicas/$name.mp3',
              fileSize: 1,
              modifiedAt: 1,
              format: 'mp3',
              addedAt: now(),
              title: name,
            ),
          ),
        );
      }
      final playlistId = await db.createPlaylist('Minha lista');
      await db.addToPlaylist(playlistId, ids);
      expect((await db.playlists()).single.trackCount, 3);
      expect((await db.playlistTracks(playlistId)).map((t) => t.title), [
        'a',
        'b',
        'c',
      ]);

      await db.reorderPlaylist(playlistId, [ids[2], ids[0], ids[1]]);
      expect((await db.playlistTracks(playlistId)).map((t) => t.title), [
        'c',
        'a',
        'b',
      ]);

      await db.removeFromPlaylist(playlistId, ids[0]);
      expect((await db.playlistTracks(playlistId)).length, 2);
      expect((await db.tracks()).length, 3);
    });
  });

  group('estatísticas', () {
    test(
      'retrospectiva soma tempo, conta concluídas e calcula sequência',
      () async {
        final folderId = await db.addFolder('/tmp/musicas');
        final trackId = await db.upsertScannedTrack(
          ScannedTrack(
            folderId: folderId,
            path: '/tmp/musicas/x.mp3',
            fileSize: 1,
            modifiedAt: 1,
            format: 'mp3',
            addedAt: now(),
            durationMs: 100000,
            title: 'X',
            artist: 'Artista',
            album: 'Álbum',
            genre: 'Rock',
          ),
        );

        await db.insertHistory(
          ListeningSession(
            trackId: trackId,
            startedAt: now(),
            day: '2026-03-01',
            listenedMs: 30000,
            counted: false,
            durationMs: 100000,
            title: 'X',
            artist: 'Artista',
            album: 'Álbum',
            genre: 'Rock',
          ),
        );
        await db.insertHistory(
          ListeningSession(
            trackId: trackId,
            startedAt: now(),
            day: '2026-03-02',
            listenedMs: 60000,
            counted: true,
            durationMs: 100000,
            title: 'X',
            artist: 'Artista',
            album: 'Álbum',
            genre: 'Rock',
          ),
        );
        await db.insertHistory(
          ListeningSession(
            trackId: trackId,
            startedAt: now(),
            day: '2026-03-04',
            listenedMs: 90000,
            counted: true,
            durationMs: 100000,
            title: 'X',
            artist: 'Artista',
            album: 'Álbum',
            genre: 'Rock',
          ),
        );

        final month = await db.retrospective(
          const StatsPeriod(year: 2026, month: 3),
        );
        expect(month.totalListenedMs, 180000);
        expect(month.playCount, 2);
        expect(month.topArtists.single.label, 'Artista');
        expect(month.bestDay?.day, '2026-03-04');
        expect(month.longestStreakDays, 2);
        expect(month.bestMonth, isNull);

        final year = await db.retrospective(const StatsPeriod(year: 2026));
        expect(year.bestMonth?.label, 'Março');
        expect(
          (await db.retrospective(const StatsPeriod(year: 2025))).hasData,
          isFalse,
        );
      },
    );

    test('histórico sobrevive à remoção da música da biblioteca', () async {
      final folderId = await db.addFolder('/tmp/musicas');
      final trackId = await db.upsertScannedTrack(
        ScannedTrack(
          folderId: folderId,
          path: '/tmp/musicas/y.mp3',
          fileSize: 1,
          modifiedAt: 1,
          format: 'mp3',
          addedAt: now(),
          title: 'Y',
          artist: 'A2',
        ),
      );
      await db.insertHistory(
        ListeningSession(
          trackId: trackId,
          startedAt: now(),
          day: '2026-05-05',
          listenedMs: 50000,
          counted: true,
          title: 'Y',
          artist: 'A2',
          durationMs: 90000,
        ),
      );
      await db.removeFolder(folderId);
      final result = await db.retrospective(
        const StatsPeriod(year: 2026, month: 5),
      );
      expect(result.topTracks.single.label, 'Y');
      expect(result.topArtists.single.label, 'A2');
    });
  });

  group('letras e configurações', () {
    test('letra manual nunca é sobrescrita pela automática', () async {
      final folderId = await db.addFolder('/tmp/musicas');
      final id = await db.upsertScannedTrack(
        ScannedTrack(
          folderId: folderId,
          path: '/tmp/musicas/z.mp3',
          fileSize: 1,
          modifiedAt: 1,
          format: 'mp3',
          addedAt: now(),
        ),
      );
      await db.saveLyrics(
        trackId: id,
        content: 'minha letra',
        isSynced: false,
        source: 'manual',
      );
      await db.saveLyrics(
        trackId: id,
        content: 'da internet',
        isSynced: true,
        source: 'lrclib',
      );
      final lyric = await db.lyrics(id);
      expect(lyric!.content, 'minha letra');
      expect(lyric.source, 'manual');

      await db.saveLyrics(
        trackId: id,
        content: 'nova versão',
        isSynced: true,
        source: 'manual',
      );
      expect((await db.lyrics(id))!.isSynced, isTrue);
    });

    test('configurações são persistidas', () async {
      await db.setSetting('cover_background', 'false');
      expect(await db.setting('cover_background'), 'false');
      await db.setSetting('cover_background', 'true');
      expect(await db.setting('cover_background'), 'true');
    });
  });

  group('períodos', () {
    test('intervalos mensal e anual estão corretos', () {
      const march = StatsPeriod(year: 2026, month: 3);
      expect(march.startDay, '2026-03-01');
      expect(march.endDayExclusive, '2026-04-01');
      const december = StatsPeriod(year: 2026, month: 12);
      expect(december.endDayExclusive, '2027-01-01');
      const year = StatsPeriod(year: 2026);
      expect(year.startDay, '2026-01-01');
      expect(year.endDayExclusive, '2027-01-01');
      expect(year.isYear, isTrue);
    });
  });
}
