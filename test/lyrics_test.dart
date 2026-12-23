import 'dart:convert';

import 'package:auristen/data/database.dart';
import 'package:auristen/data/models.dart';
import 'package:auristen/data/schema.dart';
import 'package:auristen/lyrics/lrc.dart';
import 'package:auristen/lyrics/lrclib_client.dart';
import 'package:auristen/lyrics/lyrics_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const synced =
    '[00:12.00]Primeira linha\n[00:17.50]Segunda linha\n[01:02.25]Terceira';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  group('LRC', () {
    test('lê tempos, ordena e encontra a linha atual', () {
      final doc = LrcDocument.tryParse('''
[ti:Faixa]
[ar:Artista]
[00:17.50]Segunda
[00:12.00]Primeira
[01:02.25]Terceira
''')!;
      expect(doc.lines.map((line) => line.text), [
        'Primeira',
        'Segunda',
        'Terceira',
      ]);
      expect(doc.lines.first.time, const Duration(seconds: 12));
      expect(doc.indexAt(const Duration(seconds: 5)), -1);
      expect(doc.indexAt(const Duration(seconds: 12)), 0);
      expect(doc.indexAt(const Duration(seconds: 18)), 1);
      expect(doc.indexAt(const Duration(minutes: 2)), 2);
    });

    test('aceita vários tempos na mesma linha e offset', () {
      final doc = LrcDocument.tryParse(
        '[offset:500]\n[00:10.00][00:20.00]Refrão\n[00:30.00]Fim',
      )!;
      expect(doc.lines.length, 3);
      expect(doc.lines.first.text, 'Refrão');
      // offset positivo antecipa a letra
      expect(doc.indexAt(const Duration(milliseconds: 9600)), 0);
    });

    test('texto simples não é sincronizado', () {
      expect(LrcDocument.tryParse('Apenas uma letra\nsem tempos'), isNull);
      expect(LrcDocument.tryParse('[00:10.00]Uma linha só'), isNull);
      expect(normalisePlainLyrics('  a\r\nb  '), 'a\nb');
    });
  });

  group('LRCLIB', () {
    LyricCandidate candidate({
      String title = 'Faixa',
      String artist = 'Artista',
      String album = 'Álbum',
      int duration = 200,
      bool withSynced = true,
    }) => LyricCandidate(
      trackName: title,
      artistName: artist,
      albumName: album,
      durationSeconds: duration,
      syncedLyrics: withSynced ? synced : null,
      plainLyrics: 'letra simples',
    );

    test('escolhe a versão pela duração, não a primeira da lista', () {
      final best = LrclibClient.pickBest(
        [candidate(duration: 260), candidate(duration: 201)],
        title: 'Faixa',
        artist: 'Artista',
        album: 'Álbum',
        durationMs: 200000,
      );
      expect(best!.durationSeconds, 201);
    });

    test('descarta versão muito diferente em título e duração', () {
      final best = LrclibClient.pickBest(
        [candidate(title: 'Outra música', artist: 'Outro', duration: 400)],
        title: 'Faixa',
        artist: 'Artista',
        album: 'Álbum',
        durationMs: 200000,
      );
      expect(best, isNull);
    });

    test('cliente envia só metadados e interpreta a resposta', () async {
      late Uri requested;
      final client = LrclibClient(
        client: MockClient((request) async {
          requested = request.url;
          expect(request.headers['User-Agent'], contains('Auristen'));
          return http.Response(
            jsonEncode([
              {
                'id': 7,
                'trackName': 'Faixa',
                'artistName': 'Artista',
                'albumName': 'Álbum',
                'duration': 200,
                'syncedLyrics': synced,
                'plainLyrics': 'letra',
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final candidates = await client.search(
        title: 'Faixa',
        artist: 'Artista',
        album: 'Álbum',
        durationMs: 200000,
      );
      expect(candidates.single.id, 7);
      expect(requested.host, 'lrclib.net');
      expect(requested.queryParameters, {
        'track_name': 'Faixa',
        'artist_name': 'Artista',
        'album_name': 'Álbum',
        'duration': '200',
      });
      expect(requested.queryParameters.containsKey('audio'), isFalse);
    });
  });

  group('serviço de letras', () {
    late AuristenDatabase db;
    late MusicTrack track;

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
      final folderId = await db.addFolder('/tmp/musicas');
      final id = await db.upsertScannedTrack(
        ScannedTrack(
          folderId: folderId,
          path: '/tmp/musicas/faixa.flac',
          fileSize: 1,
          modifiedAt: 1,
          format: 'flac',
          addedAt: 1,
          durationMs: 200000,
          title: 'Faixa',
          artist: 'Artista',
          album: 'Álbum',
          genre: 'Rock',
        ),
      );
      track = (await db.track(id))!;
    });

    tearDown(() => db.close());

    LyricsService service({
      List<Map<String, Object?>>? payload,
      bool fail = false,
    }) {
      return LyricsService(
        db,
        client: LrclibClient(
          client: MockClient((request) async {
            if (fail) throw http.ClientException('sem internet');
            return http.Response(jsonEncode(payload ?? []), 200);
          }),
        ),
      );
    }

    test('baixa, detecta sincronia e guarda em cache', () async {
      final lyrics = service(
        payload: [
          {
            'trackName': 'Faixa',
            'artistName': 'Artista',
            'albumName': 'Álbum',
            'duration': 200,
            'syncedLyrics': synced,
            'plainLyrics': null,
          },
        ],
      );
      final result = await lyrics.resolve(track);
      expect(result.status, LyricsStatus.downloaded, reason: result.message);
      expect(result.lyrics!.isSynced, isTrue);
      expect(result.lyrics!.source, 'lrclib');

      final second = await lyrics.resolve(track);
      expect(second.status, LyricsStatus.cached, reason: 'não busca de novo');
    });

    test('offline não quebra e informa', () async {
      final result = await service(fail: true).resolve(track);
      expect(result.status, LyricsStatus.offline);
      expect(result.lyrics, isNull);
      expect(result.message, contains('sem internet'));
    });

    test('letra manual nunca é sobrescrita pela busca automática', () async {
      final lyrics = service(
        payload: [
          {
            'trackName': 'Faixa',
            'artistName': 'Artista',
            'albumName': 'Álbum',
            'duration': 200,
            'syncedLyrics': synced,
            'plainLyrics': null,
          },
        ],
      );
      await lyrics.saveManual(track.id, 'minha versão');
      final result = await lyrics.resolve(track);
      expect(result.status, LyricsStatus.cached);
      expect(result.lyrics!.content, 'minha versão');
      expect(result.lyrics!.source, 'manual');
    });

    test('escolher outra versão substitui a manual (ação explícita)', () async {
      final lyrics = service();
      await lyrics.saveManual(track.id, 'minha versão');
      final record = await lyrics.saveCandidate(
        track.id,
        const LyricCandidate(
          trackName: 'Faixa',
          artistName: 'Artista',
          albumName: 'Álbum',
          syncedLyrics: synced,
        ),
        replaceManual: true,
      );
      expect(record.source, 'lrclib');
      expect(record.isSynced, isTrue);
      expect(record.content, contains('Primeira linha'));
    });

    test('texto simples salvo manualmente não é sincronizado', () async {
      final record = await service().saveManual(
        track.id,
        'só texto\noutra linha',
      );
      expect(record.isSynced, isFalse);
      expect(record.source, 'manual');
    });
  });
}
