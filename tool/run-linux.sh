#!/usr/bin/env bash
# Compila e abre o Auristen no Linux com um único comando.
#
#   ./tool/run-linux.sh
#
# Verifica as dependências do sistema, baixa o Flutter fixo do projeto
# (tool/flutter) e roda o app. Não instala nada sozinho: se faltar algum pacote,
# mostra o comando exato para o seu sistema.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || { echo "Não consegui entrar em $ROOT" >&2; exit 1; }

echo "Projeto: $ROOT"

if [ ! -f pubspec.yaml ]; then
  echo "" >&2
  echo "Esta pasta não parece ser a raiz do Auristen (falta pubspec.yaml)." >&2
  echo "Descompacte o ZIP de novo e rode o script de dentro da pasta que contém" >&2
  echo "as pastas lib/, android/ e linux/." >&2
  exit 1
fi

have_cmd() { command -v "$1" >/dev/null 2>&1; }
have_pkg() { pkg-config --exists "$1" >/dev/null 2>&1; }

missing=()
have_cmd curl || missing+=("curl")
have_cmd python3 || missing+=("python3")
have_cmd clang || missing+=("clang")
have_cmd cmake || missing+=("cmake")
have_cmd ninja || missing+=("ninja")
have_cmd pkg-config || missing+=("pkg-config (pkgconf)")
have_pkg gtk+-3.0 || missing+=("gtk3 (headers do GTK 3)")
have_pkg alsa || missing+=("alsa-lib (headers do ALSA)")

if [ ${#missing[@]} -gt 0 ]; then
  echo "" >&2
  echo "Faltam dependências do sistema:" >&2
  for item in "${missing[@]}"; do echo "  - $item" >&2; done
  echo "" >&2
  if have_cmd pacman; then
    echo "No Arch/Manjaro, rode:" >&2
    echo "  sudo pacman -S --needed base-devel clang cmake ninja pkgconf gtk3 xz alsa-lib mpv" >&2
  elif have_cmd apt; then
    echo "No Debian/Ubuntu, rode:" >&2
    echo "  sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libasound2-dev libmpv-dev mpv" >&2
  elif have_cmd dnf; then
    echo "No Fedora, rode:" >&2
    echo "  sudo dnf install clang cmake ninja-build pkgconf-pkg-config gtk3-devel xz-devel alsa-lib-devel mpv-libs-devel mpv" >&2
  else
    echo "Instale os equivalentes no seu sistema e rode de novo." >&2
  fi
  echo "" >&2
  echo "Depois deste passo, rode ./tool/run-linux.sh novamente." >&2
  exit 1
fi

# libmpv é carregada em tempo de execução pelo backend de áudio; sem ela o app
# abre mas não toca. Avisa sem impedir a compilação.
if ! have_pkg mpv && ! ldconfig -p 2>/dev/null | grep -q "libmpv\.so"; then
  echo "" >&2
  echo "Aviso: libmpv não encontrada. Para tocar áudio no Linux instale o mpv:" >&2
  if have_cmd pacman; then echo "  sudo pacman -S --needed mpv" >&2
  elif have_cmd apt; then echo "  sudo apt install libmpv2 mpv" >&2
  else echo "  instale o pacote mpv do seu sistema" >&2
  fi
  echo "" >&2
fi

chmod +x tool/flutter 2>/dev/null || true

# Reparo único: builds criados antes da correção do CMake ficam reconfigurando
# para sempre ("build.ninja still dirty"). A pasta build/ é só saída de
# compilação, então apagá-la é seguro: suas músicas e o banco ficam intactos.
MARKER="build/linux/.auristen-cmake-v2"
if [ -d build/linux ] && [ ! -f "$MARKER" ]; then
  echo "Limpando a pasta de compilação antiga..."
  rm -rf build/linux
fi
mkdir -p build/linux 2>/dev/null && : > "$MARKER" 2>/dev/null || true

echo "Baixando/verificando o Flutter fixo (só na primeira vez)..."
if ! ./tool/flutter --version; then
  echo "" >&2
  echo "Falha ao preparar o Flutter. Verifique sua conexão e o espaço em disco" >&2
  echo "(o SDK ocupa cerca de 1 GB em ~/.cache/flutter-sdk)." >&2
  exit 1
fi

echo "Baixando as dependências do projeto (flutter pub get)..."
if ! ./tool/flutter pub get; then
  echo "" >&2
  echo "Falha no flutter pub get. Copie a mensagem acima para pedir ajuda." >&2
  exit 1
fi

echo "Compilando e abrindo o Auristen..."
export LC_NUMERIC=C
[ -f /usr/lib/libgcc_s.so.1 ] && export LD_PRELOAD="/usr/lib/libgcc_s.so.1${LD_PRELOAD:+:$LD_PRELOAD}"
exec ./tool/flutter run -d linux "$@"
