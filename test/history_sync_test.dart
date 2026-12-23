import 'dart:convert';

import 'package:auristen/data/database.dart';
import 'package:auristen/data/schema.dart';
import 'package:auristen/stats/history_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Map<String, Object?> listen(
  int startedAt,
  String title, {
  String artist = 'Banda',
  int listenedMs = 180000,
  String day = '2026-12-10',
}) => {
  'started_at': startedAt,
  'day': day,
  'listened_ms': listenedMs,
  'counted': 1,
  'title': title,
  'artist': artist,
  'album': 'Disco',
  'genre': 'Rock',
  'duration_ms': 200000,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  Future<({AuristenDatabase db, Database raw})> openDb() async {
    final raw = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        // Sem isto, abrir ':memory:' duas vezes devolve o MESMO banco, e os
        // dois "aparelhos" do teste de ida e volta dividiriam os dados.
        singleInstance: false,
        version: schemaVersion,
        onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: (d, _) async {
          for (final statement in schemaStatements) {
            await d.execute(statement);
          }
        },
      ),
    );
    return (db: AuristenDatabase.forTesting(raw), raw: raw);
  }

  group('formato do arquivo', () {
    test('o nome do arquivo identifica aparelho e data', () {
      final name = historyFileName(
        device: 'celular',
        now: DateTime(2026, 12, 7),
      );
      expect(name, 'auristen-historico-celular-2026-12-07.json');
      expect(looksLikeHistoryFile(name), isTrue);
      expect(looksLikeHistoryFile('musicas.json'), isFalse);
      expect(looksLikeHistoryFile('auristen-historico-x.txt'), isFalse);
    });

    test('exportar e ler de volta devolve as mesmas ouvidas', () {
      final rows = [listen(1000, 'Coração'), listen(2000, 'Ação', artist: 'Ñ')];
      final text = encodeHistory(
        rows,
        device: 'celular',
        appVersion: '1.0.1',
        now: DateTime.utc(2026, 12, 17),
      );
      final parsed = parseHistory(text);
      expect(parsed.skipped, 0);
      expect(parsed.rows, hasLength(2));
      expect(parsed.rows.first['title'], 'Coração');
      expect(parsed.rows.last['artist'], 'Ñ');
      expect(parsed.rows.first['listened_ms'], 180000);
      final header = jsonDecode(text) as Map<String, dynamic>;
      expect(header['kind'], historyFileKind);
      expect(header['count'], 2);
      expect(header['app_version'], '1.0.1');
    });

    test('arquivos que não servem dão mensagem clara', () {
      expect(() => parseHistory('isso não é json'), throwsFormatException);
      expect(() => parseHistory('[1, 2]'), throwsFormatException);
      expect(
        () => parseHistory(jsonEncode({'kind': 'outra-coisa', 'format': 1})),
        throwsFormatException,
      );
      expect(
        () => parseHistory(
          jsonEncode({'kind': historyFileKind, 'format': 1, 'history': 'x'}),
        ),
        throwsFormatException,
      );
    });

    test('formato de uma versão mais nova pede para atualizar o app', () {
      final text = jsonEncode({
        'kind': historyFileKind,
        'format': historyFormatVersion + 1,
        'history': [],
      });
      expect(
        () => parseHistory(text),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('atualize'),
          ),
        ),
      );
    });

    test('linhas inválidas são ignoradas, as boas entram', () {
      final text = jsonEncode({
        'kind': historyFileKind,
        'format': 1,
        'history': [
          listen(1000, 'Boa'),
          {'started_at': 'ontem', 'day': '2026-12-10', 'listened_ms': 5},
          {'started_at': 2000, 'day': '10/12/2026', 'listened_ms': 5},
          {'started_at': 3000, 'day': '2026-12-10', 'listened_ms': -1},
          'lixo',
        ],
      });
      final parsed = parseHistory(text);
      expect(parsed.rows, hasLength(1));
      expect(parsed.skipped, 4);
    });
  });

  group('importar para o banco', () {
    test('importar o mesmo arquivo duas vezes não duplica', () async {
      final (:db, raw: _) = await openDb();
      addTearDown(db.close);
      final rows = [listen(1000, 'A'), listen(2000, 'B'), listen(3000, 'C')];

      final first = await db.importHistory(rows);
      expect(first.added, 3);
      expect(first.duplicates, 0);

      final second = await db.importHistory(rows);
      expect(second.added, 0);
      expect(second.duplicates, 3);
      expect(await db.historyCount(), 3);
    });

    test('soma o que só existe no outro aparelho e mantém o que já havia', () async {
      final (:db, :raw) = await openDb();
      addTearDown(db.close);
      await raw.insert('play_history', {...listen(1000, 'Daqui'), 'track_id': null});

      final result = await db.importHistory([
        listen(1000, 'Daqui'), // já existe
        listen(5000, 'Do celular'),
      ]);
      expect(result.added, 1);
      expect(result.duplicates, 1);
      expect(await db.historyCount(), 2);
    });

    test('duas ouvidas da mesma música em momentos diferentes entram', () async {
      final (:db, raw: _) = await openDb();
      addTearDown(db.close);
      final result = await db.importHistory([
        listen(1000, 'Repetida'),
        listen(9000, 'Repetida'),
      ]);
      expect(result.added, 2);
    });

    test('ida e volta entre dois aparelhos fecha com o mesmo total', () async {
      final pc = await openDb();
      final phone = await openDb();
      addTearDown(pc.db.close);
      addTearDown(phone.db.close);

      await pc.db.importHistory([listen(1000, 'PC 1'), listen(2000, 'PC 2')]);
      await phone.db.importHistory([listen(3000, 'Celular 1')]);

      // O celular exporta, o PC importa.
      final fromPhone = parseHistory(
        encodeHistory(
          await phone.db.historyRows(),
          device: 'celular',
          appVersion: '1.0.1',
          now: DateTime.utc(2026, 12, 17),
        ),
      );
      expect((await pc.db.importHistory(fromPhone.rows)).added, 1);

      // O PC exporta (agora com tudo), o celular importa só o que faltava.
      final fromPc = parseHistory(
        encodeHistory(
          await pc.db.historyRows(),
          device: 'computador',
          appVersion: '1.0.1',
          now: DateTime.utc(2026, 12, 17),
        ),
      );
      final back = await phone.db.importHistory(fromPc.rows);
      expect(back.added, 2);
      expect(back.duplicates, 1);

      expect(await pc.db.historyCount(), 3);
      expect(await phone.db.historyCount(), 3);
    });
  });
}
