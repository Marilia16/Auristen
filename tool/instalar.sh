#!/usr/bin/env bash
# Instala o Auristen na sua conta e cria um atalho no menu do sistema.
#
#   ./tool/instalar.sh              # compila em release e instala
#   ./tool/instalar.sh --debug      # usa build debug (mais rápido de compilar)
#   ./tool/instalar.sh --bundle DIR # instala um bundle já compilado
#   ./tool/instalar.sh --remover    # desfaz a instalação (não toca nas músicas)
#
# Tudo fica dentro de ~/.local (ou de $AURISTEN_PREFIX, se você definir):
#   ~/.local/share/auristen/app/auristen        o executável
#   ~/.local/share/applications/auristen.desktop  atalho no menu
#   ~/.local/share/icons/hicolor/NxN/apps/auristen.png  ícone (48 a 512 px)
#   ~/.local/bin/auristen                       comando no terminal
#
# A biblioteca, o banco e as configurações continuam em
# ~/.local/share/app.auristen.auristen (ou ~/.local/share/auristen no Android);
# desinstalar o atalho não apaga nada do seu acervo.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

PREFIX="${AURISTEN_PREFIX:-$HOME/.local}"
APP_DIR="$PREFIX/share/auristen"
DESKTOP_DIR="$PREFIX/share/applications"
ICON_THEME="$PREFIX/share/icons/hicolor"
ICON_SIZES="48 64 128 256 512"
BIN_DIR="$PREFIX/bin"
MODE="release"
BUNDLE=""
REMOVE=0

usage() {
  cat <<'TXT'
Instala o Auristen na sua conta e cria um atalho no menu do sistema.

  ./tool/instalar.sh              compila em release e instala
  ./tool/instalar.sh --debug      usa build debug (mais rápido de compilar)
  ./tool/instalar.sh --bundle DIR instala um bundle já compilado
  ./tool/instalar.sh --remover    desfaz o atalho (não toca nas músicas)
TXT
}

while [ $# -gt 0 ]; do
  case "$1" in
    --debug) MODE="debug"; shift ;;
    --bundle) BUNDLE="${2:-}"; shift 2 ;;
    --prefix) PREFIX="${2:-}"; shift 2 ;;
    --remover|--remove) REMOVE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Opção desconhecida: $1" >&2; usage >&2; exit 2 ;;
  esac
done

APP_DIR="$PREFIX/share/auristen"
DESKTOP_DIR="$PREFIX/share/applications"
ICON_THEME="$PREFIX/share/icons/hicolor"
ICON_SIZES="48 64 128 256 512"
BIN_DIR="$PREFIX/bin"
DESKTOP_FILE="$DESKTOP_DIR/auristen.desktop"
# Ícone antigo (SVG roxo): removido para não ter prioridade sobre os PNGs.
OLD_ICON_FILE="$ICON_THEME/scalable/apps/auristen.svg"

if [ "$REMOVE" = "1" ]; then
  rm -f "$DESKTOP_FILE" "$BIN_DIR/auristen"
  rm -rf "$APP_DIR"
  rm -f "$OLD_ICON_FILE"
  for size in $ICON_SIZES; do
    rm -f "$ICON_THEME/${size}x${size}/apps/auristen.png"
  done
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$DESKTOP_DIR" >/dev/null 2>&1 || true
  fi
  echo "Atalho removido. Suas músicas, playlists e histórico continuam intactos."
  exit 0
fi

if [ -z "$BUNDLE" ]; then
  case "$MODE" in
    debug) BUNDLE="$ROOT/build/linux/x64/debug/bundle" ;;
    *) BUNDLE="$ROOT/build/linux/x64/release/bundle" ;;
  esac
fi

NEED_BUILD=0
if [ ! -x "$BUNDLE/auristen" ]; then
  NEED_BUILD=1
  echo "Ainda não existe um app compilado em: $BUNDLE"
elif [ "$BUNDLE" = "$ROOT/build/linux/x64/$MODE/bundle" ] && \
     [ -n "$(find lib linux pubspec.yaml pubspec.lock assets -newer "$BUNDLE/auristen" -type f 2>/dev/null | head -n 1)" ]; then
  # O código mudou depois do último build: instalar o build antigo deixaria o
  # app instalado diferente do que roda no ./tool/run-linux.sh.
  NEED_BUILD=1
  echo "O código mudou desde o último build ($MODE); recompilando para instalar a versão atual."
fi

if [ "$NEED_BUILD" = "1" ]; then
  echo "Compilando agora ($MODE). Isso pode levar alguns minutos."
  echo
  if [ ! -f "$ROOT/.dart_tool/package_config.json" ]; then
    "$ROOT/tool/flutter" pub get || { echo "Falha no 'pub get'." >&2; exit 1; }
  fi
  FLAGS=(build linux --"$MODE")
  if [ -f "$ROOT/.dart_tool/package_config.json" ]; then
    FLAGS+=(--no-pub)
  fi
  "$ROOT/tool/flutter" "${FLAGS[@]}" || {
    echo
    echo "A compilação falhou. Se a mensagem citar memória, feche outros apps e"
    echo "tente de novo; se citar pacotes do sistema, rode ./tool/run-linux.sh"
    echo "uma vez para ver o comando de instalação do seu Arch."
    exit 1
  }
fi

if [ ! -x "$BUNDLE/auristen" ]; then
  echo "Não encontrei o executável em $BUNDLE/auristen" >&2
  exit 1
fi

mkdir -p "$APP_DIR" "$DESKTOP_DIR" "$BIN_DIR" || exit 1
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR"
cp -a "$BUNDLE/." "$APP_DIR/" || { echo "Falha ao copiar o app." >&2; exit 1; }
chmod +x "$APP_DIR/auristen"

rm -f "$OLD_ICON_FILE"
for size in $ICON_SIZES; do
  if [ -f "$ROOT/assets/icons/auristen-$size.png" ]; then
    mkdir -p "$ICON_THEME/${size}x${size}/apps"
    cp "$ROOT/assets/icons/auristen-$size.png" \
      "$ICON_THEME/${size}x${size}/apps/auristen.png"
  fi
done

cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=Auristen
GenericName=Reprodutor de música
Comment=Suas músicas locais, offline, sem conta
Exec=env LC_NUMERIC=C LD_PRELOAD=/usr/lib/libgcc_s.so.1 $APP_DIR/auristen
TryExec=$APP_DIR/auristen
Icon=auristen
Terminal=false
Categories=AudioVideo;Audio;Player;
Keywords=musica;música;player;offline;
StartupWMClass=auristen
EOF

ln -sfn "$APP_DIR/auristen" "$BIN_DIR/auristen"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$DESKTOP_DIR" >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t "$PREFIX/share/icons/hicolor" >/dev/null 2>&1 || true
fi

echo
echo "Pronto! Auristen instalado em $APP_DIR"
echo "  • Atalho no menu do sistema: procure por \"Auristen\""
echo "  • Comando no terminal: auristen"
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *)
    echo
    echo "O comando 'auristen' só funciona depois de adicionar $BIN_DIR ao PATH."
    echo "No fish, rode uma vez:"
    echo "  fish_add_path $BIN_DIR"
    ;;
esac
