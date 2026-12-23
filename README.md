<div align="center">
  <img src="assets/icons/auristen-256.png" width="96" alt="Auristen logo">
  <h1>Auristen</h1>
  A personal, local, offline music player <br>
  Play the music you already have — no account, no ads, no internet.
  <br><br>
  <a href="https://github.com/Marilia16/Auristen/releases/latest"><img src="https://img.shields.io/github/v/release/Marilia16/Auristen?label=version" alt="Latest version"></a>
  <a href="https://github.com/Marilia16/Auristen/releases"><img src="https://img.shields.io/github/downloads/Marilia16/Auristen/total?label=downloads" alt="Downloads"></a>
  <a href="https://github.com/Marilia16/Auristen/commits/main"><img src="https://img.shields.io/github/last-commit/Marilia16/Auristen?label=last%20commit" alt="Last commit"></a>
  <a href="https://github.com/Marilia16/Auristen/stargazers"><img src="https://img.shields.io/github/stars/Marilia16/Auristen" alt="Stars"></a>
  <br><br>
  <a href="https://github.com/Marilia16/Auristen/releases/latest"><b>⬇️ Download the latest version</b></a>
  &nbsp;·&nbsp; Android (APK) &nbsp;·&nbsp; Linux (AppImage) &nbsp;·&nbsp; Windows (coming soon)
  <br><br>
  <sub>🇬🇧 English &nbsp;·&nbsp; <a href="#sobre">🇧🇷 Português</a></sub>
</div>

<div align="center">
  <img src="docs/img/biblioteca.png" width="48%" alt="Auristen library">
  <img src="docs/img/player.png" width="48%" alt="Auristen player">
</div>

## About

Auristen is a music player for **Android** and **Linux** that plays the audio files you already have on your device. It reads the folders you choose, shows your library and keeps everything in a database on the device itself.

There are no accounts, servers, ads or data collection. Nothing is moved, copied or deleted from your music folders, and playing local music does not use the internet.

Besides playing music, Auristen keeps track of what you really listened to and builds your **recap**: your most played songs and artists, your listening streak and, in the yearly recap, your top month. If you use the app on your phone and on your computer, you can **merge the listening history of both devices** with a single file, with no server in between.

## Features

- **Your library, your way**: pick your folders and Auristen reads title, artist and cover art from your files (MP3, FLAC, M4A, OGG, Opus and WAV). Rescanning only reads what is new or changed; a file that disappeared is flagged, not deleted. Removing a folder from the app never deletes any file.
- **Browsing**: Songs, Artists, Playlists and Favorites, as a grid or a list.
- **Search and first-letter filter**: find a song among thousands by typing part of its name (accents and case are ignored), or filter by the first letter in Songs and Artists.
- **⋮ menu on every song**: play next, favorite, add to a playlist or to the end of the queue, without cluttering the screen with buttons.
- **Player**: reorderable queue, shuffle, repeat (queue or song), volume and a progress bar. It shows the cover art, with an optional blurred background and an accent color taken from the cover.
- **Controls outside the app**: notification and lock screen on Android.
- **Playlists**: create, rename, reorder, pick a cover and delete, without touching any file.
- **Recap**: counts the time you actually listened (pausing or skipping ahead does not count) and only counts a listen from 50% of the song.
- **History across devices**: export your history to a `.json` file and import it on the other device. The two are added together, with no duplicates.
- **Lyrics**: optional lookup on [LRCLIB](https://lrclib.net) when you ask for it, or paste your own (plain text or synced LRC).
- **Light, dark or automatic theme**, applied instantly.

## Installation

Download the file for your device from the [latest release](https://github.com/Marilia16/Auristen/releases/latest), in the **Assets** section (ignore "Source code": it is just the project's code).

### Android

1. Download `auristen.apk` and open it on your phone.
2. Allow installing unknown apps when Android asks.
3. If Google Play Protect warns that the app is not verified, tap **Install anyway**. It shows up because the app does not come from the Play Store.

To update, install the new version over the old one: your library, playlists and history are kept.

### Linux (64-bit)

1. Download `Auristen-<version>-x86_64.AppImage`.
2. Make it executable (right click → Properties → Permissions → *Allow executing as a program*) and double-click it.

The audio player is bundled inside the file, so there is nothing else to install. If it does not open, see [docs/BAIXAR-NO-LINUX.md](docs/BAIXAR-NO-LINUX.md) (in Portuguese: FUSE, application menu and more).

### Windows

> [!NOTE]
> **We are working on a Windows version.** There is no release date yet. For now Auristen is available only for Android and Linux. When the Windows version is ready, it will show up in the repository's [Releases](https://github.com/Marilia16/Auristen/releases).

## Recap across devices

1. On the source device: **Settings → Export history**. It saves an `auristen-historico-...json` file.
2. Move the file to the other device (Syncthing, Drive, a cable, whatever you prefer).
3. On the other device: **Settings → Import history**.

Each listen is identified by the moment it started, the song and the time listened, so importing the same file again does not duplicate anything. Only the history travels; favorites and playlists depend on each device's own songs and stay where they are.

## Privacy

Everything stays in the local database and in the app's cover cache folder. No audio, tag or history leaves the device. Playing local music does not use the internet. The lyrics lookup on LRCLIB, when you ask for it, sends only the title, artist, album and duration. The only thing the app writes outside its database is the history file, in the folder you choose when exporting.

## Development

Auristen is written in [Flutter](https://flutter.dev) (Dart). The database is SQLite, audio is [just_audio](https://pub.dev/packages/just_audio) (on Linux, through `just_audio_media_kit`/mpv), the Android notification comes from `audio_service`, and folders on Android are read through the system picker (SAF).

```sh
./tool/run-linux.sh        # checks dependencies, prepares the pinned Flutter and opens the app
./tool/flutter test        # runs the tests
./tool/build-apk.sh        # Android APK in dist/ (needs JDK 17 and the Android SDK)
./tool/gerar-appimage.sh   # Linux AppImage in dist/
```

Build details are in [docs/BUILD.md](docs/BUILD.md) (in Portuguese). Release AppImages are built on GitHub (`.github/workflows/appimage.yml`) when a `v*` tag is pushed, on Ubuntu 22.04 so they open on more distros.

```
lib/
  core/      preferences and app information
  data/      schema, models and SQLite repository
  library/   folder scanning and folder picker
  playback/  playback controller + audio_service bridge
  stats/     listened time and history transfer between devices
  lyrics/    LRCLIB client and synced lyrics
  ui/        screens (home, player, queue, playlists, settings)
test/        tests for data, stats, search, theme and history
docs/        build and installation guides
tool/        scripts for running, installing, APK and AppImage
```

The APK is signed with the debug key, enough to install on your own device.

## Found a bug or have a suggestion?

Open an *issue* in the **Issues** tab of this repository. Tell us what happened, on which system (Android or Linux) and the app version (Settings → About). Screenshots, error messages and steps to reproduce help a lot, but any information is welcome. Ideas for improvements are welcome too.

## Disclaimer

> [!IMPORTANT]
> Auristen is a player. It plays files you already have and does not download, host or distribute music. What you play, and where it comes from, is up to you.

Auristen is not affiliated with LRCLIB or any of the other projects mentioned here.

---

<div align="right"><sub><a href="#about">🇬🇧 Read in English</a></sub></div>

## Sobre

O Auristen é um reprodutor de música para **Android** e **Linux** que toca os arquivos de áudio que você já tem no aparelho. Ele lê as pastas que você escolher, mostra a sua biblioteca e guarda tudo em um banco de dados no próprio aparelho.

Não existe conta, servidor, anúncio nem coleta de dados. Nada é movido, copiado ou apagado das suas pastas de música, e tocar música local não usa internet.

Além de tocar, o Auristen guarda o que você realmente ouviu e monta a sua **retrospectiva**: as músicas e artistas mais ouvidos, a sequência de dias ouvindo e, na retrospectiva anual, o mês com mais reprodução. E, se você usa o app no celular e no computador, dá para **somar o histórico dos dois aparelhos** com um arquivo, sem nenhum servidor no meio.

## Funções

- **Sua biblioteca, do seu jeito**: escolha as pastas e o Auristen lê título, artista e capa dos arquivos (MP3, FLAC, M4A, OGG, Opus e WAV). Reescanear só relê o que é novo ou mudou; arquivo que sumiu é marcado, não apagado. Remover uma pasta do app nunca apaga os arquivos.
- **Navegação**: Músicas, Artistas, Playlists e Favoritas, em grade ou em lista.
- **Busca e filtro por letra**: ache uma música no meio de milhares digitando um pedaço do nome (ignora acento e maiúsculas), ou filtre pela letra inicial em Músicas e Artistas.
- **Menu ⋮ em cada música**: tocar em seguida, favoritar, adicionar à playlist ou ao fim da fila, sem encher a tela de botões.
- **Player**: fila que dá para reordenar, modo aleatório, repetir (fila ou música), volume e barra de progresso. Mostra a capa, com fundo opcional borrado e cor de destaque tirada da capa.
- **Controles fora do app**: notificação e tela de bloqueio no Android.
- **Playlists**: criar, renomear, reordenar, escolher capa e excluir, sem tocar nos arquivos.
- **Retrospectiva**: conta o tempo realmente ouvido (pausar ou pular para frente não conta) e só considera uma ouvida a partir de 50% da música.
- **Histórico entre aparelhos**: exporte o histórico em um arquivo `.json` e importe no outro aparelho. Os dois se somam, sem duplicar nada.
- **Letras**: busca opcional no [LRCLIB](https://lrclib.net) quando você pede, ou cole a sua (texto simples ou LRC sincronizado).
- **Tema claro, escuro ou automático**, que muda na hora.

## Instalação

Baixe o arquivo do seu aparelho na [última versão](https://github.com/Marilia16/Auristen/releases/latest), na seção **Assets** (ignore os "Source code", que são só o código do projeto).

### Android

1. Baixe o `auristen.apk` e abra o arquivo no celular.
2. Permita instalar apps desconhecidos, quando o Android pedir.
3. Se aparecer o aviso do Google Play Protect (app não verificado), toque em **Instalar mesmo assim**. Ele aparece porque o app não vem da Play Store.

Para atualizar, instale a versão nova por cima: biblioteca, playlists e histórico são mantidos.

### Linux (64 bits)

1. Baixe o `Auristen-<versão>-x86_64.AppImage`.
2. Marque como executável (botão direito → Propriedades → Permissões → *Permitir executar como programa*) e dê duplo clique.

O player de áudio já vem dentro do arquivo, não precisa instalar mais nada. Se não abrir, veja [docs/BAIXAR-NO-LINUX.md](docs/BAIXAR-NO-LINUX.md) (FUSE, menu de aplicativos e mais).

<details>
<summary>Instalar com atalho no menu (a partir do código)</summary>

```sh
./tool/instalar.sh          # compila em release e instala
./tool/instalar.sh --debug  # usa o build debug, mais rápido
./tool/instalar.sh --remover
```

O atalho vai para `~/.local/share/applications/auristen.desktop`, o executável para `~/.local/share/auristen/app/` e o comando `auristen` para `~/.local/bin` (no fish, rode `fish_add_path ~/.local/bin`). Remover o atalho não mexe na biblioteca nem no banco.

</details>

### Windows

> [!NOTE]
> **Estamos trabalhando em uma versão para Windows.** Ainda não há data de lançamento. Por enquanto o Auristen está disponível só para Android e Linux. Quando a versão para Windows ficar pronta, ela aparecerá nas [Releases](https://github.com/Marilia16/Auristen/releases) do repositório.

## Retrospectiva entre aparelhos

1. No aparelho de origem: **Configurações → Exportar histórico**. Ele salva um arquivo `auristen-historico-...json`.
2. Leve o arquivo para o outro aparelho (Syncthing, Drive, cabo, o que preferir).
3. No outro aparelho: **Configurações → Importar histórico**.

Cada ouvida é identificada pelo momento em que começou, a música e o tempo ouvido, então importar o mesmo arquivo de novo não duplica nada. Só o histórico viaja; favoritas e playlists dependem das músicas de cada aparelho e ficam onde estão.

## Privacidade

Tudo fica no banco local e na pasta de cache de capas do app. Nenhum áudio, tag ou histórico sai do aparelho. Tocar música local não usa internet. A busca de letras no LRCLIB, quando você pede, envia só título, artista, álbum e duração. A única coisa que o app grava fora do banco é o arquivo de histórico, na pasta que você escolher ao exportar.

## Desenvolvimento

O Auristen é escrito em [Flutter](https://flutter.dev) (Dart). O banco é SQLite, o áudio é [just_audio](https://pub.dev/packages/just_audio) (no Linux, via `just_audio_media_kit`/mpv), a notificação do Android vem do `audio_service` e as pastas no Android são lidas pelo seletor do sistema (SAF).

```sh
./tool/run-linux.sh        # confere as dependências, prepara o Flutter fixo e abre o app
./tool/flutter test        # roda os testes
./tool/build-apk.sh        # APK do Android em dist/ (precisa de JDK 17 e Android SDK)
./tool/gerar-appimage.sh   # AppImage do Linux em dist/
```

Se você já tem o Flutter: `flutter pub get`, `flutter test`, `flutter run -d linux` (precisa de GTK e mpv) e `flutter build apk`. Dependências, compilação e roteiro de testes em [docs/BUILD.md](docs/BUILD.md). O AppImage das versões é gerado no GitHub (`.github/workflows/appimage.yml`) ao enviar uma tag `v*`, no Ubuntu 22.04, para abrir em mais distros.

```
lib/
  core/      preferências e informações do app
  data/      esquema, modelos e repositório SQLite
  library/   varredura de pastas e seletor de pasta
  playback/  controlador de reprodução + ponte com o audio_service
  stats/     tempo ouvido e troca de histórico entre aparelhos
  lyrics/    cliente do LRCLIB e letras sincronizadas
  ui/        telas (início, player, fila, playlists, configurações)
test/        testes de dados, estatísticas, busca, tema e histórico
docs/        guias de compilação e de instalação
tool/        scripts de execução, instalação, APK e AppImage
```

O APK sai assinado com a chave de debug, suficiente para instalar no seu próprio aparelho.

## Encontrei um problema ou tenho uma sugestão

Abra uma *issue* na aba **Issues** deste repositório. Conte o que aconteceu, em qual sistema (Android ou Linux) e a versão do app (Configurações → Sobre). Prints, mensagens de erro e passos para repetir ajudam muito, mas qualquer informação já serve. Ideias de melhoria também são bem-vindas.

## Aviso

> [!IMPORTANT]
> O Auristen é um player. Ele toca arquivos que você já tem e não baixa, hospeda nem distribui músicas. O que você toca e de onde vem é por sua conta.

O Auristen não tem relação com o LRCLIB nem com os outros projetos citados aqui.
