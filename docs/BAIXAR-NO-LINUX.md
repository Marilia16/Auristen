# Auristen no Linux (AppImage)

O jeito mais simples de usar o Auristen no Linux: **um arquivo só**, sem instalar
nada e sem terminal.

## Como abrir

1. Baixe o arquivo `Auristen-1.0.1-x86_64.AppImage` (na página de *Releases*).
2. Deixe o arquivo executável:
   - **Pelo gerenciador de arquivos:** botão direito no arquivo → *Propriedades*
     → *Permissões* → marque *Permitir executar como programa* (no KDE:
     *Executável*).
   - Ou, se preferir o terminal: `chmod +x Auristen-1.0.1-x86_64.AppImage`
3. Dê **duplo clique**.

Pronto. O áudio (mpv) já vem dentro do arquivo, não precisa instalar mais nada.

## Se não abrir

- Algumas distros novas não trazem o **FUSE 2**, que o AppImage usa. Instale:
  - Ubuntu/Debian: `sudo apt install libfuse2` (no 24.04: `libfuse2t64`)
  - Fedora: `sudo dnf install fuse fuse-libs`
  - Arch: `sudo pacman -S fuse2`
- Sem instalar nada, dá para abrir por um terminal com:
  `./Auristen-1.0.1-x86_64.AppImage --appimage-extract-and-run`

## Aparecer no menu de aplicativos

O AppImage não cria atalho sozinho. Para ter o Auristen no menu, use um
integrador, como o **Gear Lever** (Flathub) ou o **AppImageLauncher**: ao abrir o
arquivo ele pergunta se quer integrar ao sistema.

## Suas músicas e dados

A biblioteca, o histórico, as playlists e as configurações ficam em
`~/.local/share/app.auristen.auristen`, fora do AppImage. Trocar de versão (baixar
um AppImage novo) **não apaga nada**. Para remover o app, basta apagar o arquivo
`.AppImage`; seus dados continuam lá.

## Limites

- Só para computadores de 64 bits (x86_64). ARM (Raspberry Pi) não está incluído.
- O arquivo é grande (cerca de 90 MB) porque leva o player de áudio junto.
