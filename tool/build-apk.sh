#!/usr/bin/env bash
# Gera o APK do Auristen para instalar no Android.
#
#   ./tool/build-apk.sh            # APK release (instalável por sideload)
#   ./tool/build-apk.sh --split    # um APK por arquitetura (menores)
#
# O APK sai em dist/auristen.apk (ou dist/*.apk com --split).
#
# Pré-requisitos: Flutter (o mesmo de tool/flutter), Java 17 e o Android SDK.
# No Arch, o caminho mais simples é instalar o Android Studio (pacote
# android-studio) e abrir uma vez para baixar o SDK, ou usar os pacotes AUR
# android-sdk, android-sdk-platform-tools e android-sdk-build-tools.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

SPLIT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --split) SPLIT=1; shift ;;
    --help|-h) sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Opção desconhecida: $1" >&2; exit 2 ;;
  esac
done

problem() {
  echo
  echo "$1"
  echo
  echo "No Arch, instale o Android Studio (pacote android-studio em AUR) e"
  echo "abra-o uma vez em Tools > SDK Manager para baixar o SDK, ou instale"
  echo "android-sdk, android-sdk-platform-tools e android-sdk-build-tools."
  echo "Depois exporte ANDROID_HOME (ou ANDROID_SDK_ROOT) e rode de novo:"
  echo "  set -x ANDROID_HOME \$HOME/Android/Sdk   # fish"
  echo
  exit 1
}

if ! command -v java >/dev/null 2>&1; then
  problem "Java não encontrado. O Gradle do Android precisa do JDK 17."
fi

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
if [ ! -d "$SDK" ]; then
  problem "Android SDK não encontrado em $SDK."
fi
export ANDROID_HOME="$SDK"
export ANDROID_SDK_ROOT="$SDK"

if [ ! -x "$ROOT/tool/flutter" ]; then
  echo "O launcher ./tool/flutter não está executável (chmod +x tool/flutter)." >&2
  exit 1
fi

if [ ! -f "$ROOT/.dart_tool/package_config.json" ]; then
  "$ROOT/tool/flutter" pub get || exit 1
fi

FLAGS=(build apk --release)
if [ "$SPLIT" = "1" ]; then
  FLAGS+=(--split-per-abi)
fi

echo "Compilando o APK... a primeira execução baixa dependências do Gradle."
"$ROOT/tool/flutter" "${FLAGS[@]}" || {
  echo
  echo "A compilação falhou. Rode 'flutter doctor -v' com o mesmo Flutter para"
  echo "ver o que falta no Android SDK."
  exit 1
}

mkdir -p dist
OUT="$ROOT/build/app/outputs/flutter-apk"
if [ "$SPLIT" = "1" ]; then
  cp -f "$OUT"/*.apk dist/ 2>/dev/null
  echo "APKs gerados em dist/:"
  ls -1 dist/*.apk
else
  cp -f "$OUT/app-release.apk" dist/auristen.apk
  echo "APK pronto: dist/auristen.apk"
fi
echo
echo "No celular, permita 'instalar apps desconhecidos' para o app de arquivos"
echo "usado no envio e toque no APK. O Auristen não pede conta nem internet"
echo "para tocar música."
