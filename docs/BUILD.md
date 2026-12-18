# Instalação e compilação

## Requisitos comuns

- Flutter 3.50 ou mais recente (Dart 3.14+).
- Dependências do projeto: `flutter pub get`.

Neste workspace existe um wrapper com versão fixa do SDK: `tool/flutter`
(baixa o Flutter 3.50.3 para `~/.cache/flutter-sdk` quando necessário). Se você
já tem Flutter instalado, use `flutter` normalmente.

## Linux (desktop)

O caminho mais curto é o script do projeto, que verifica o que falta e mostra o
comando de instalação do seu sistema:

```sh
./tool/run-linux.sh
```

Ele baixa o Flutter fixo em `~/.cache/flutter-sdk` na primeira execução (cerca
de 1 GB) e depois compila e abre o app.

### Arch / Manjaro

```sh
sudo pacman -S --needed base-devel clang cmake ninja pkgconf gtk3 xz alsa-lib mpv
```

### Debian / Ubuntu

```sh
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev \
  libasound2-dev libmpv-dev mpv
```

### Fedora

```sh
sudo dnf install clang cmake ninja-build pkgconf-pkg-config gtk3-devel xz-devel \
  alsa-lib-devel mpv-libs-devel mpv
```

- `libmpv`/`mpv` é usada pelo `just_audio_media_kit`, o backend de áudio do
  Linux.
- Os headers do ALSA são necessários para o áudio ALSA/PulseAudio.
- O `linux/CMakeLists.txt` desliga o passo opcional de mimalloc do
  `media_kit_libs_linux` 1.2.1: o comando dele chama `cd` como programa e quebra
  builds limpos. O objeto não é linkado, então o áudio não muda.
- O mesmo arquivo liga `CMAKE_SUPPRESS_REGENERATION`: o Flutter já roda o CMake
  antes de cada build, e deixar o ninja reconfigurar sozinho gerava o erro
  `manifest 'build.ninja' still dirty after 100 tries` em algumas máquinas.
- Os avisos de `make_directory` vêm do plugin de áudio e são silenciados aqui
  (com `CMP0218 NEW` em CMake 4.1+, que exige a política para respeitar
  `CMAKE_WARN_DEPRECATED`).

Compilar e rodar:

```sh
flutter pub get
flutter test                 # testes de dados, estatísticas e contador de escuta
flutter build linux --release
flutter run -d linux
```

O executável sai em `build/linux/x64/release/bundle/auristen`.

### O que testar no Linux

1. Configurações → Adicionar pasta → escolha uma pasta com MP3/FLAC/M4A/OGG/WAV.
2. A varredura mostra progresso; as músicas aparecem durante a leitura.
3. Toque uma música: o player abre com capa, controles e barra de progresso.
4. Ajuste o volume, aleatório e repetir; confira a fila (ícone no topo).
5. Feche e reabra: biblioteca, favoritas, playlists e histórico continuam.
6. Adicione uma pasta, reescaneie, renomeie um arquivo fora do app e reescaneie:
   o registro antigo fica como ausente e o novo é indexado.

## Android

Requisitos:

- Android SDK + platform tools (`flutter doctor` precisa aprovar o Android).
- Dispositivo ou emulador com Android 7.0+ (o `audio_service` e o SAF pedem API
  21+; o projeto usa o `minSdk` padrão do Flutter).

O manifesto já inclui permissões de reprodução em segundo plano, o serviço de
mídia e o receptor de botões de mídia, e `MainActivity` herda de
`AudioServiceActivity` — sem isso a notificação e a tela de bloqueio não
funcionam.

```sh
flutter pub get
flutter build apk --release     # APK em build/app/outputs/flutter-apk/
flutter run -d <device-id>
```

Ao abrir, conceda a permissão de notificações (Android 13+) para ver os controles
na gaveta e na tela de bloqueio.

### O que testar no Android

- Reprodução com o app em segundo plano: notificação com capa, título, artista,
  play/pause, próxima/anterior; controles na tela de bloqueio.
- Pausar, atender uma ligação, voltar: o tempo pausado não entra no histórico.
- Bloquear/desbloquear a tela: a reprodução continua.
- Importação de pasta via SAF: ao tocar em "Adicionar pasta", escolha a pasta de
  músicas no seletor do sistema e confirme o acesso. A varredura começa em
  seguida e as faixas aparecem aos poucos.

## Windows

O código não tem dependência exclusiva de Linux na camada Dart, mas o backend de
áudio e os plugins não foram configurados nem testados. Não há suporte prometido.

## Limitações desta versão

- Letras (LRCLIB, edição manual) e retrospectiva já têm interface, mas não foram
  vistas rodando aqui (sem Android SDK/GTK neste ambiente).
- O ambiente de desenvolvimento usado para gerar este código não tem GTK, CMake,
  Android SDK nem MPV, então **não foi possível compilar nem executar o app
  aqui**. A verificação feita foi `flutter analyze` (sem problemas) e
  `flutter test` (35 testes passando).

## Android: ajuste no plugin `shared_storage`

O plugin `shared_storage` 0.8.1 (seletor de pastas do Android) está sem manutenção e
não compila com o Gradle 9 do projeto. Antes de gerar o APK pela primeira vez,
corrija o `build.gradle` dele na sua cópia local do pub (`~/.pub-cache`). Isso fica
fora do projeto, então precisa ser refeito em cada máquina (e se rodar
`flutter pub cache clean`). No bash:

```sh
P=~/.pub-cache/hosted/pub.dev/shared_storage-0.8.1/android
cp $P/build.gradle $P/build.gradle.bak
sed -i 's/jcenter()/mavenCentral()/g' $P/build.gradle           # jcenter foi removido
sed -i -E 's/compileSdkVersion [0-9]+/compileSdkVersion 35/' $P/build.gradle
grep -q namespace $P/build.gradle || {                           # exigido pelo AGP novo
  PKG=$(grep -o 'package="[^"]*"' $P/src/main/AndroidManifest.xml | cut -d'"' -f2)
  sed -i "0,/^android {/s//android {\n    namespace '$PKG'/" $P/build.gradle
}
# Java e Kotlin no mesmo alvo (17)
grep -q compileOptions $P/build.gradle || sed -i '/namespace /a\    compileOptions {\n        sourceCompatibility JavaVersion.VERSION_17\n        targetCompatibility JavaVersion.VERSION_17\n    }' $P/build.gradle
```

No fish, troque `P=...` por `set P ~/.pub-cache/hosted/pub.dev/shared_storage-0.8.1/android`
e use `if not grep -q ...; ...; end` no lugar dos `||`. O AppImage do Linux não
precisa disso (o plugin só é usado no Android).

### Se o app fechar ao tocar música (só no APK de release)

O ícone da notificação (`drawable/ic_stat_music`) é procurado pelo nome em tempo de
execução. O arquivo `android/app/src/main/res/raw/keep.xml` impede o build de
release de apagá-lo; não remova.

