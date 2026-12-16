# Project notes

freecode reads this file before every change. Add anything it should always remember about this project.

## Auristen notes
- Flutter app (Android + Linux). DB schema copied verbatim into lib/data/schema.dart; do not alter tables.
- Stack: sqflite(+ffi on Linux), audio_metadata_reader, just_audio(+media_kit on Linux), audio_service, shared_storage for SAF.
- Scanner only reads files; never move/delete originals. Missing files => is_missing=1.
- UI text is Portuguese. Tests: `flutter test` (test/auristen_test.dart).
- Progress: DB+scanner+SAF import+player+queue+playlists+settings+lyrics UI+retrospective UI implemented. Remaining: real-device verification.
- Cannot build/run here (no GTK/CMake/Android SDK/MPV). Verify with `./tool/flutter analyze` + `./tool/flutter test` (35 tests).
- `tool/flutter` bootstraps pinned Flutter 3.50.3 into ~/.cache/flutter-sdk; `tool/extract_flutter.py` unpacks only needed SDK parts.
- Lyrics (LRC/LRCLIB/manual) and retrospective UI are implemented; 29 tests pass.
- Preview serves docs/status.html via `python3 tool/serve_status.py` (app itself cannot run here).
- tool/flutter needs `touch -d 2030-01-01` on bin/cache/flutter_tools.snapshot after a fresh bootstrap.
- Linux build verified: `flutter build linux --debug` works (disabling MIMALLOC_USE_STATIC_LIBS as a normal var is required; a CACHE FORCE entry makes ninja loop "still dirty").
- `dart-sdk/bin/snapshots/analysis_server_aot.dart.snapshot` was deleted here to free disk: `flutter analyze` needs it, `flutter test` does not.
- Screenshots of the real app live in docs/img/ and are shown by docs/status.html.

## Estado verificado (última rodada)
- 45 testes passando; build Linux debug/release OK com swap temporário (contêiner tem 4 GB e sem swap o compilador é morto por OOM).
- Sem libmpv, o app abre e mostra aviso "Áudio desativado" (antes morria em main.dart com Unhandled Exception).
- `./tool/instalar.sh --bundle DIR --prefix PREFIX` testado: cria .desktop, ícone, symlink em bin/ e remove sem tocar na biblioteca.
- Retrospectiva lista apenas períodos com histórico (`periodsWithHistory`).
- Ordem alfabética com acentos em `lib/data/alphabetical.dart` (aplicada em `tracks()` e `byArtist()`).
- APK não gerado: falta JDK/Android SDK neste ambiente; `tool/build-apk.sh` documenta o caminho no Arch.
- Tentativa de APK nesta rodada: JDK 17 + SDK Android (platform 36, build-tools 36) instalados à mão; download oficial funcionou só pelo curl e o Java precisou de `-Djava.net.preferIPv6Addresses=true` (o container resolve só IPv6). O daemon do Gradle foi morto por OOM com 4 GB, então nenhum APK foi gerado. Nada disso ficou no projeto: SDK removido, gradle.properties está no valor original.
