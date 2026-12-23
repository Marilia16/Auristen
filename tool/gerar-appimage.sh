#!/usr/bin/env bash
# Gera um AppImage do Auristen: um único arquivo que a pessoa baixa, marca como
# executável (ou só dá duplo clique) e abre, sem terminal e sem o projeto.
#
#   ./tool/gerar-appimage.sh                 compila em release e empacota
#   ./tool/gerar-appimage.sh --bundle DIR    empacota um bundle já compilado
#   ./tool/gerar-appimage.sh --sem-mpv       não leva o libmpv dentro (o app
#                                            passa a exigir o mpv instalado)
#
# O arquivo sai em dist/Auristen-<versão>-x86_64.AppImage.
#
# IMPORTANTE para quem vai distribuir: um AppImage só roda em distros com a
# glibc igual ou mais nova que a da máquina onde ele foi gerado. Gerar no Arch
# (glibc muito nova) funciona bem no seu computador, mas pode não abrir em
# Ubuntu/Debian mais antigos. Para distribuir, gere numa distro mais velha: o
# workflow em .github/workflows/appimage.yml faz isso no Ubuntu 22.04.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

ARCH="x86_64"
BUNDLE=""
WITH_MPV=1
OUT=""

usage() {
  sed -n '2,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

while [ $# -gt 0 ]; do
  case "$1" in
    --bundle) BUNDLE="${2:-}"; shift 2 ;;
    --sem-mpv) WITH_MPV=0; shift ;;
    --saida) OUT="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Opção desconhecida: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [ "$(uname -m)" != "$ARCH" ]; then
  echo "Este script gera AppImage para $ARCH; esta máquina é $(uname -m)." >&2
  exit 1
fi

VERSION="$(sed -n 's/^version: *\([0-9][0-9.]*\).*/\1/p' pubspec.yaml | head -n 1)"
VERSION="${VERSION:-0}"
[ -n "$OUT" ] || OUT="$ROOT/dist/Auristen-$VERSION-$ARCH.AppImage"

WORK="$ROOT/build/appimage"
APPDIR="$WORK/AppDir"
TOOLS="$WORK/tools"
APPS_URL="https://github.com"
APPIMAGETOOL="$TOOLS/appimagetool-$ARCH.AppImage"
LINUXDEPLOY="$TOOLS/linuxdeploy-$ARCH.AppImage"

# As ferramentas são AppImages; este modo evita precisar do FUSE instalado.
export APPIMAGE_EXTRACT_AND_RUN=1
# Cortar símbolos das bibliotecas copiadas quebra algumas delas.
export NO_STRIP=1

# ---------------------------------------------------------------- 1) bundle
if [ -z "$BUNDLE" ]; then
  BUNDLE="$ROOT/build/linux/x64/release/bundle"
  NEED_BUILD=0
  if [ ! -x "$BUNDLE/auristen" ]; then
    NEED_BUILD=1
  elif [ -n "$(find lib linux pubspec.yaml pubspec.lock assets -newer "$BUNDLE/auristen" -type f 2>/dev/null | head -n 1)" ]; then
    echo "O código mudou desde o último build; recompilando."
    NEED_BUILD=1
  fi
  if [ "$NEED_BUILD" = "1" ]; then
    echo "Compilando o app (release). Isso pode levar alguns minutos."
    chmod +x tool/flutter 2>/dev/null || true
    if [ ! -f "$ROOT/.dart_tool/package_config.json" ]; then
      ./tool/flutter pub get || { echo "Falha no 'pub get'." >&2; exit 1; }
    fi
    ./tool/flutter build linux --release --no-pub || {
      echo "A compilação falhou. Rode ./tool/run-linux.sh uma vez para ver" >&2
      echo "quais pacotes do sistema estão faltando." >&2
      exit 1
    }
  fi
fi
if [ ! -x "$BUNDLE/auristen" ]; then
  echo "Não encontrei o executável em $BUNDLE/auristen" >&2
  exit 1
fi

# ------------------------------------------------------------ 2) ferramentas
mkdir -p "$TOOLS"
fetch_tool() {
  local file="$1" url="$2"
  if [ ! -x "$file" ]; then
    echo "Baixando $(basename "$file")..."
    curl -fsSL -o "$file.part" "$url" || { rm -f "$file.part"; return 1; }
    mv "$file.part" "$file"
    chmod +x "$file"
  fi
}
fetch_tool "$APPIMAGETOOL" \
  "$APPS_URL/AppImage/appimagetool/releases/download/continuous/appimagetool-$ARCH.AppImage" \
  || { echo "Não consegui baixar o appimagetool (precisa de internet)." >&2; exit 1; }
if [ "$WITH_MPV" = "1" ]; then
  fetch_tool "$LINUXDEPLOY" \
    "$APPS_URL/linuxdeploy/linuxdeploy/releases/download/continuous/linuxdeploy-$ARCH.AppImage" \
    || { echo "Não consegui baixar o linuxdeploy (precisa de internet)." >&2; exit 1; }
fi

# ------------------------------------------------------------- 3) montar AppDir
echo "Montando o AppDir..."
rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/lib/auristen" "$APPDIR/usr/share/applications"
cp -a "$BUNDLE/." "$APPDIR/usr/lib/auristen/" || { echo "Falha ao copiar o app." >&2; exit 1; }
chmod +x "$APPDIR/usr/lib/auristen/auristen"

for size in 48 64 128 256 512; do
  icon="$ROOT/assets/icons/auristen-$size.png"
  if [ -f "$icon" ]; then
    mkdir -p "$APPDIR/usr/share/icons/hicolor/${size}x${size}/apps"
    cp "$icon" "$APPDIR/usr/share/icons/hicolor/${size}x${size}/apps/auristen.png"
  fi
done
if [ -f "$ROOT/assets/icons/auristen-512.png" ]; then
  cp "$ROOT/assets/icons/auristen-512.png" "$APPDIR/auristen.png"
  ln -sf auristen.png "$APPDIR/.DirIcon"
else
  echo "Aviso: assets/icons/auristen-512.png não existe; o AppImage ficará sem ícone." >&2
fi

cat > "$APPDIR/auristen.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Auristen
GenericName=Reprodutor de música
Comment=Suas músicas locais, offline, sem conta
Exec=auristen
Icon=auristen
Terminal=false
Categories=AudioVideo;Audio;Player;
Keywords=musica;música;player;offline;
StartupWMClass=auristen
X-AppImage-Version=$VERSION
EOF
cp "$APPDIR/auristen.desktop" "$APPDIR/usr/share/applications/auristen.desktop"

cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/sh
# Ponto de entrada do AppImage: ajusta o ambiente e abre o Auristen.
HERE="$(dirname "$(readlink -f "$0")")"

# O mpv (som) interpreta números conforme o idioma; "C" evita erro com vírgula.
export LC_NUMERIC=C
# Bibliotecas levadas dentro do AppImage (libmpv e as que ela usa).
export LD_LIBRARY_PATH="$HERE/usr/lib:$HERE/usr/lib/auristen/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# Mesmo ajuste do atalho instalado por tool/instalar.sh: usa o libgcc_s do
# sistema, se existir em um dos lugares comuns.
for lib in /usr/lib/libgcc_s.so.1 /lib/x86_64-linux-gnu/libgcc_s.so.1 \
  /usr/lib/x86_64-linux-gnu/libgcc_s.so.1 /usr/lib64/libgcc_s.so.1; do
  if [ -e "$lib" ]; then
    export LD_PRELOAD="$lib${LD_PRELOAD:+:$LD_PRELOAD}"
    break
  fi
done

exec "$HERE/usr/lib/auristen/auristen" "$@"
EOF
chmod +x "$APPDIR/AppRun"

# ------------------------------------------------------------ 4) levar o libmpv
if [ "$WITH_MPV" = "1" ]; then
  MPV_LIB="$(ldconfig -p 2>/dev/null | awk '/libmpv\.so\.[0-9]+ / {print $NF; exit}')"
  if [ -z "$MPV_LIB" ]; then
    echo "Não achei o libmpv neste sistema, e o AppImage precisa levá-lo dentro." >&2
    echo "Instale o pacote e rode de novo:" >&2
    echo "  Arch:          sudo pacman -S --needed mpv" >&2
    echo "  Debian/Ubuntu: sudo apt install libmpv2     (ou libmpv1 no Ubuntu 22.04)" >&2
    echo "  Fedora:        sudo dnf install mpv-libs" >&2
    echo "Ou gere sem ele (exige mpv instalado em quem for usar): --sem-mpv" >&2
    exit 1
  fi
  echo "Levando o libmpv ($MPV_LIB) e as bibliotecas dele..."
  "$LINUXDEPLOY" --appdir "$APPDIR" --library "$MPV_LIB" >"$WORK/linuxdeploy.log" 2>&1 || {
    echo "O linuxdeploy falhou. Veja o log em $WORK/linuxdeploy.log" >&2
    tail -n 15 "$WORK/linuxdeploy.log" >&2
    exit 1
  }
fi

# ------------------------------------------- 5) tirar o que o sistema já fornece
# O app usa o GTK do próprio sistema. Estas bibliotecas são compartilhadas com
# ele: levar uma cópia mais velha (da máquina que gerou o AppImage) faz o GTK
# do sistema carregar a versão errada e pode quebrar o app em distros novas.
# Elas existem em qualquer desktop com GTK, então ficam de fora.
HOST_LIBS=(
  libglib-2.0 libgobject-2.0 libgio-2.0 libgmodule-2.0 libgthread-2.0
  libgdk_pixbuf-2.0 libffi libpcre2-8 libmount libblkid libselinux
  libsystemd libudev libdbus-1 libcairo libcairo-gobject libpango-1.0
  libpangocairo-1.0 libpangoft2-1.0 libpixman-1 libharfbuzz libgraphite2
  libfontconfig libfreetype libthai libdatrie libwayland-cursor
  libwayland-egl libxkbcommon libepoxy
)
for name in "${HOST_LIBS[@]}"; do
  rm -f "$APPDIR/usr/lib/$name".so*
done

# O linuxdeploy troca o ícone da raiz por uma versão pequena; volta o de 512 px.
if [ -f "$ROOT/assets/icons/auristen-512.png" ]; then
  rm -f "$APPDIR/auristen.png" "$APPDIR/.DirIcon"
  cp "$ROOT/assets/icons/auristen-512.png" "$APPDIR/auristen.png"
  ln -s auristen.png "$APPDIR/.DirIcon"
fi

# --------------------------------------------------------------- 6) empacotar
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
echo "Gerando o AppImage..."
ARCH="$ARCH" "$APPIMAGETOOL" --no-appstream "$APPDIR" "$OUT" >"$WORK/appimagetool.log" 2>&1 || {
  echo "O appimagetool falhou. Veja o log em $WORK/appimagetool.log" >&2
  tail -n 15 "$WORK/appimagetool.log" >&2
  exit 1
}
chmod +x "$OUT"

echo
echo "Pronto! $OUT ($(du -h "$OUT" | cut -f1))"
echo "Para abrir: dê duplo clique, ou marque como executável (botão direito >"
echo "Propriedades > Permissões) ou rode: chmod +x \"$OUT\" && \"$OUT\""
echo "Se não abrir, instale o FUSE 2 (libfuse2 / fuse2) ou rode com:"
echo "  \"$OUT\" --appimage-extract-and-run"
