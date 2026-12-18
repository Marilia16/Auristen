<div align="center">
  <img src="assets/icons/auristen-256.png" width="96" alt="Logo do Auristen">
  <h1>Auristen</h1>
  Um reprodutor de música pessoal, local e offline <br>
  Toque as músicas que você já tem, sem conta, sem anúncios e sem internet.
  <br><br>
  <a href="https://github.com/Marilia16/Auristen/releases/latest"><img src="https://img.shields.io/github/v/release/Marilia16/Auristen?label=vers%C3%A3o" alt="Última versão"></a>
  <a href="https://github.com/Marilia16/Auristen/releases"><img src="https://img.shields.io/github/downloads/Marilia16/Auristen/total?label=downloads" alt="Downloads"></a>
  <a href="https://github.com/Marilia16/Auristen/commits/main"><img src="https://img.shields.io/github/last-commit/Marilia16/Auristen?label=%C3%BAltimo%20commit" alt="Último commit"></a>
  <a href="https://github.com/Marilia16/Auristen/stargazers"><img src="https://img.shields.io/github/stars/Marilia16/Auristen" alt="Estrelas"></a>
  <br><br>
  <a href="https://github.com/Marilia16/Auristen/releases/latest"><b>⬇️ Baixar a última versão</b></a>
  &nbsp;·&nbsp; Android (APK) &nbsp;·&nbsp; Linux (AppImage)
</div>

<!--
  IMAGENS: coloque prints do app em docs/img/ (por exemplo tela-biblioteca.png
  e tela-player.png). Depois apague a linha de abertura e a de fechamento deste
  comentário, deixando só o bloco abaixo.

<div align="center">
  <img src="docs/img/tela-biblioteca.png" width="48%" alt="Biblioteca">
  <img src="docs/img/tela-player.png" width="48%" alt="Player">
</div>
-->

## Sobre

O Auristen é um reprodutor de música para **Android** e **Linux** que toca os arquivos de áudio que você já tem no aparelho. Ele lê as pastas que você escolher, mostra a sua biblioteca e guarda tudo em um banco de dados no próprio aparelho.

Não existe conta, servidor, anúncio nem coleta de dados. Nada é movido, copiado ou apagado das suas pastas de música, e tocar música local não usa internet.

Além de tocar, o Auristen guarda o que você realmente ouviu e monta a sua **retrospectiva**: as músicas, artistas e gêneros mais ouvidos, o mês de destaque, a sequência de dias ouvindo. E, se você usa o app no celular e no computador, dá para **somar o histórico dos dois aparelhos** com um arquivo, sem nenhum servidor no meio.

## Funções

- **Sua biblioteca, do seu jeito**: escolha as pastas e o Auristen lê título, artista, álbum, gênero e capa dos arquivos (MP3, FLAC, M4A, OGG, Opus e WAV). Reescanear só relê o que é novo ou mudou; arquivo que sumiu é marcado, não apagado. Remover uma pasta do app nunca apaga os arquivos.
- **Navegação**: Músicas, Álbuns, Artistas, Gêneros, Playlists e Favoritas, em grade ou em lista.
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

1. Baixe o `Auristen-<versão>.apk` e abra o arquivo no celular.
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
