import 'package:auristen/data/models.dart';
import 'package:auristen/library/scanner.dart';
import 'package:auristen/main.dart' as app;
import 'package:auristen/ui/app_shell.dart';
import 'package:flutter_test/flutter_test.dart';

/// Compiles the whole app (including every screen) and checks the pieces the
/// scanner relies on. Keeps `flutter test` able to catch UI type errors when
/// the analyzer is unavailable.
void main() {
  test('o app e as telas compilam', () {
    expect(app.AuristenApp, isNotNull);
    expect(AppShell, isNotNull);
    expect(LibraryScanner, isNotNull);
  });

  test('progresso da varredura tem texto legível em cada etapa', () {
    const starting = ScanProgress(
      running: true,
      message: 'Procurando arquivos...',
    );
    expect(starting.label, 'Procurando arquivos...');

    const found = ScanProgress(running: true, filesFound: 10, processed: 0);
    expect(found.label, 'Lendo 10 arquivos...');

    const reading = ScanProgress(
      running: true,
      filesFound: 10,
      processed: 3,
      currentFile: 'faixa.mp3',
    );
    expect(reading.label, '3 de 10 • faixa.mp3');
    expect(reading.fraction, closeTo(0.3, 0.001));

    const done = ScanProgress(done: true, added: 8, message: '8 novas.');
    expect(done.label, '8 novas.');
  });

  test('copyWith consegue limpar arquivo atual e mensagem', () {
    const progress = ScanProgress(
      running: true,
      filesFound: 2,
      currentFile: 'a.mp3',
      message: 'Procurando...',
    );
    final cleared = progress.copyWith(currentFile: null, message: null);
    expect(cleared.currentFile, isNull);
    expect(cleared.message, isNull);
    expect(progress.currentFile, 'a.mp3', reason: 'original não muda');
  });
}
