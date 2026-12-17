import 'package:auristen/core/app_settings.dart';
import 'package:auristen/data/database.dart';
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

  test('sem escolha salva, o tema segue o sistema', () async {
    final settings = AppSettings(db);
    await settings.load();
    expect(settings.theme, AppTheme.system);
  });

  test('a escolha de tema avisa o app na hora e é lembrada', () async {
    final settings = AppSettings(db);
    await settings.load();

    var notified = 0;
    settings.addListener(() => notified++);

    await settings.setTheme(AppTheme.dark);
    expect(settings.theme, AppTheme.dark);
    expect(notified, 1);

    // Escolher o mesmo tema de novo não faz nada.
    await settings.setTheme(AppTheme.dark);
    expect(notified, 1);

    // Um "novo início do app" lê o que foi salvo.
    final reopened = AppSettings(db);
    await reopened.load();
    expect(reopened.theme, AppTheme.dark);

    await settings.setTheme(AppTheme.light);
    await reopened.load();
    expect(reopened.theme, AppTheme.light);
  });

  test('valor salvo desconhecido volta para o sistema', () async {
    await db.setSetting(AppSettings.themeKey, 'roxo');
    final settings = AppSettings(db);
    await settings.load();
    expect(settings.theme, AppTheme.system);
  });
}
