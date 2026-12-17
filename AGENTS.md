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

## Busca, filtro por letra e ícone
- Abas Músicas e Artistas usam `FilterableLibrary` (`lib/ui/library_filter.dart`): campo de busca + ícone de filtro que abre uma folha com as letras (Todas, #, A-Z; etiqueta "Letra X ✕" quando ativo). Lógica pura em `lib/data/alphabetical.dart` (`initialLetter`, `searchKey`, `matchesSearch`: ignora acento/caixa/apóstrofo; todas as palavras digitadas precisam aparecer). Ao tocar numa música, a fila é sempre a biblioteca inteira (busca/filtro só ajudam a achar; não limitam a fila). Favoritas e Playlists não têm filtro.
- Testes novos em `test/library_filter_test.dart` (não rodados no contêiner: sem Flutter).
- Ícone: fonte em `assets/icons/icon_source.jpg`; `python3 tool/gen_icons.py` regenera os PNGs do Android (clássico + adaptativo, fundo `#2B221D`) e do Linux (`assets/icons/auristen-N.png`). Notificação de reprodução usa `drawable/ic_stat_music` (silhueta). `tool/instalar.sh` instala os PNGs em hicolor e apaga o `auristen.svg` antigo; a janela usa `gtk_window_set_default_icon_name("auristen")`.
- Tema: `AppTheme` (sistema/claro/escuro) em `AppSettings`, salvo na chave `theme_mode`; `main.dart` escuta as configurações e a tela Configurações tem um `SegmentedButton`. Teste em `test/theme_setting_test.dart`.
- Patches locais em `~/.pub-cache/.../shared_storage-0.8.1/android/build.gradle` (jcenter→mavenCentral, namespace, Java 17, compileSdk 35) são necessários para compilar o APK com Gradle 9; ficam fora do projeto.

## Versão 1.0.1: menu de três pontinhos
- Versão em `lib/core/app_info.dart` (`appVersion`), igual à de `pubspec.yaml` (`1.0.1+2`); `test/version_test.dart` confere. Aparece em Configurações → Sobre e no User-Agent do LRCLIB.
- `TrackActionsButton` (`lib/ui/track_actions.dart`) é o botão ⋮ de cada música: Tocar em seguida, Favoritar, Adicionar à playlist, Adicionar ao fim da fila (+ Remover da playlist dentro de playlists). Usado em Músicas, Favoritas, `CollectionPage` (artista/álbum, agora Stateful) e página da playlist. A estrela/botão de playlist soltos saíram das linhas; favoritas ganham uma estrela pequena indicativa. O menu de segurar continua.

## Sincronizar a retrospectiva (histórico) entre aparelhos
- Manual, por arquivo JSON. Formato e regras (puro Dart) em `lib/stats/history_sync.dart`: `kind: auristen-historico`, `format: 1`, lista `history` com as colunas de `play_history` (sem `id`/`track_id`). Dedupe por `historyKey` (started_at + título + artista + listened_ms), então importar o mesmo arquivo de novo não duplica.
- Banco: `historyRows()` e `importHistory()` (transação única) em `lib/data/database.dart`. Telas/arquivos em `lib/stats/history_transfer.dart`; botões em Configurações → "Retrospectiva entre aparelhos".
- Android: importar = `saf.openDocument` (seletor de arquivos) + `getDocumentContent`; exportar = `saf.openDocumentTree(grantWritePermission: true, persistablePermission: false)` + `saf.createFileAsBytes`. Assinaturas conferidas no código do shared_storage v0.8.1 (GitHub). Linux: caminho digitado (arquivo, ou pasta com `auristen-historico-*.json`).
- Só o histórico viaja. Favoritas/playlists não (dependem das músicas de cada aparelho).
- Testes: `test/history_sync_test.dart` (não rodados no contêiner).

## AppImage (Linux)
- `tool/gerar-appimage.sh` monta `build/appimage/AppDir` (bundle em `usr/lib/auristen/`, `AppRun`, `.desktop`, ícones), leva o `libmpv` + dependências com o `linuxdeploy` (`--library`), REMOVE as libs que o GTK do sistema também usa (glib, cairo, pango, wayland… lista `HOST_LIBS`) e empacota com o `appimagetool`. Saída: `dist/Auristen-<versão>-x86_64.AppImage`.
- `AppRun` define `LC_NUMERIC=C`, `LD_LIBRARY_PATH` (usr/lib e usr/lib/auristen/lib) e o mesmo `LD_PRELOAD` do libgcc_s do atalho do `instalar.sh`.
- O `media_kit` tenta `libmpv.so`, `libmpv.so.2` e `libmpv.so.1` (conferido no código), então serve o libmpv de qualquer distro.
- Gerar numa distro com glibc velha (CI: `ubuntu-22.04` em `.github/workflows/appimage.yml`, dispara em tag `v*`). Gerado no Arch só roda em distros de glibc igual ou mais nova.
- Testado no contêiner só o empacotamento com um app de mentirinha (AppRun, libmpv carregado de dentro, sem libs faltando). NÃO testado com o Flutter real nem em distros de verdade. Guia do usuário: `docs/BAIXAR-NO-LINUX.md`.

## Android: ícone da notificação e `res/raw/keep.xml`
- `androidNotificationIcon: 'drawable/ic_stat_music'` (lib/main.dart) é resolvido pelo NOME em tempo de execução. Sem `android/app/src/main/res/raw/keep.xml` (`tools:keep="@drawable/*"`), o build de release apaga o ícone, o `audio_service` chama `setSmallIcon(0)` e o app FECHA ao tocar a primeira música ("auristen fechou porque este app tem um bug"). Builds de debug não mostram o problema (não encolhem recursos). Não remover o keep.xml.
