# Auristen

**Versão 1.0.1**

Reprodutor de música pessoal, local e offline, em Flutter. Nada de contas,
servidor, nuvem ou coleta de dados. O app apenas lê os arquivos que você aponta.

## Baixar e usar no Linux (sem projeto, sem terminal)

Quem só quer usar o app baixa o **AppImage** (um arquivo só, com o player de
áudio dentro) e dá duplo clique: veja `docs/BAIXAR-NO-LINUX.md`. Para gerar o
arquivo: `./tool/gerar-appimage.sh` (sai em `dist/Auristen-<versão>-x86_64.AppImage`).
Para distribuir, use o workflow `.github/workflows/appimage.yml`: ao enviar uma
tag como `v1.0.1` para o GitHub, ele gera o AppImage no Ubuntu 22.04 (abre em
mais distros que um gerado no Arch) e o anexa à Release.

## O que já funciona

- Retrospectiva entre aparelhos: Configurações → *Exportar histórico* salva um
  arquivo `auristen-historico-...json`; *Importar histórico* lê o arquivo de
  outro aparelho e soma ao histórico daqui, sem duplicar (pode importar o mesmo
  arquivo várias vezes). Só o histórico viaja; o app continua sem conta nem
  servidor. O único arquivo que o app grava fora do banco é esse, na pasta que
  você escolher ao exportar.
- Banco SQLite local com exatamente o esquema de `uploads/auristen_schema.sql`
  (`lib/data/schema.dart`). Nenhuma tabela foi alterada.
- Importação de pastas (Linux: caminho no disco), listagem e remoção da
  biblioteca. Remover uma pasta apaga só as linhas do banco, nunca arquivos.
- Varredura em segundo plano com progresso por arquivo, leitura de tags e capa
  incorporada (MP3/FLAC/M4A/OGG/Opus/WAV) via `audio_metadata_reader`.
- "Reescanear" relê apenas arquivos novos ou com `modified_at` diferente.
  Arquivos que sumiram são marcados `is_missing`, não apagados.
- Arquivo corrompido ou sem tags não interrompe a varredura. Sem tags, o título
  cai para o nome do arquivo e os demais campos para "Desconhecido".
- Reprodução com `just_audio` (Linux via `just_audio_media_kit`), fila com
  reordenar/remover/limpar, aleatório, repetir (fila/música), volume e barra de
  progresso interativa.
- Controles na notificação e na tela de bloqueio no Android (`audio_service`).
- Player com capa, título, artista, álbum, favoritos e fundo opcional com a capa
  borrada (padrão desligado no Android e ligado no Linux), com cor de destaque
  derivada da capa via `ColorScheme.fromImageProvider`.
- Navegação em Músicas, Álbuns, Artistas, Gêneros, Playlists e Favoritas, com
  alternância grade/lista.
- Playlists: criar, renomear, adicionar músicas, remover, reordenar, escolher
  capa e excluir (sem apagar arquivos). Nenhuma playlist inteligente.
- Estatísticas: cada sessão é gravada em `play_history` com o tempo realmente
  ouvido; pausa e busca não contam; `counted = 1` só a partir de 50% da duração.
  O histórico guarda cópia de título/artista/álbum/gênero.
- Consultas de retrospectiva (mês/ano, tops, dia, sequência, mês destaque) já
  implementadas e testadas no banco.
- Tema claro/escuro seguindo o sistema, atualizando em tempo real; preto no
  escuro. Preferências persistidas na tabela `settings`.

## Android: importação por SAF

- "Adicionar pasta" abre o seletor de pastas do sistema e guarda a permissão de
  leitura (persistida entre reinícios).
- A varredura percorre a árvore escolhida, ignora o que não é áudio e lê as tags
  copiando cada arquivo alterado para um temporário — o original nunca é
  alterado e a cópia é apagada em seguida. Arquivos acima de 128 MB são
  indexados pelo nome, sem copiar.
- Remover a pasta devolve a permissão e apaga só as linhas do banco.

## Ainda não verificado

- Testes em dispositivo real: este ambiente não tem Android SDK, GTK, CMake nem
  MPV, então o app não pôde ser compilado/executado aqui. A importação SAF é
  coberta por testes com um substituto da API do Android (`test/saf_scan_test.dart`).
- Letras e retrospectiva ainda não foram vistas visualmente.

## Telas

Capturas do app compilado rodando, com uma pasta de teste importada:
[biblioteca](docs/img/biblioteca.png) e [player](docs/img/player.png).

## Como rodar

No Linux (Arch, Debian/Ubuntu ou Fedora), o script confere as dependências,
prepara o Flutter fixo e abre o app:

```sh
./tool/run-linux.sh
```

Se você já tem Flutter instalado, os comandos equivalentes são:

```sh
flutter pub get
flutter test
flutter run -d linux      # requer GTK + MPV
flutter build apk         # requer Android SDK
```

Passo a passo de dependências, compilação e roteiro de testes em
[docs/BUILD.md](docs/BUILD.md).

## Privacidade

Tudo fica no banco local e na pasta de cache de capas
(`getApplicationSupportDirectory`). Nenhum áudio, tag ou histórico sai do
dispositivo. Tocar música local não usa internet. Se uma letra for buscada no
LRCLIB no futuro, só título, artista, álbum e duração serão enviados.

## Estrutura

```
lib/
  core/      preferências do app
  data/      esquema, modelos e repositório SQLite
  library/   varredura de pastas e seletor de pasta
  playback/  controlador de reprodução + bridge audio_service
  stats/     contador de tempo ouvido (testado)
  ui/        telas (shell, player, fila, playlists, configurações)
test/        testes de dados, estatísticas e contador de escuta
docs/        instruções de compilação
```

## Instalar com atalho no Linux

```sh
./tool/instalar.sh          # compila em release e instala
./tool/instalar.sh --debug  # usa o build debug, mais rápido
./tool/instalar.sh --remover
```

O atalho vai para `~/.local/share/applications/auristen.desktop` (aparece no menu
do sistema), o executável para `~/.local/share/auristen/app/` e o comando
`auristen` para `~/.local/bin` (no fish, rode `fish_add_path ~/.local/bin`).
Desinstalar o atalho não mexe na biblioteca nem no banco.

## Gerar o APK do Android

```sh
./tool/build-apk.sh          # dist/auristen.apk
./tool/build-apk.sh --split  # um APK por arquitetura
```

Precisa do JDK 17 e do Android SDK (`ANDROID_HOME`), que este ambiente de nuvem
não tem — o script explica o que instalar no Arch. O APK assina com a chave de
debug, suficiente para instalar no seu próprio aparelho.

Se você preferir pedir o APK para outra IA ou compilar em outra máquina, o
arquivo [PROMPT-APK.md](PROMPT-APK.md) traz um prompt pronto, com versões e
passos de verificação, para colar junto com o ZIP do projeto.
