#!/usr/bin/env bash
# Compila Estrattore come app universale (Apple Silicon + Intel) e la impacchetta.
# Requisiti: macOS 13+, Xcode o Command Line Tools con Swift 5.9+ (Xcode 26 per Liquid Glass).
#   ./scripts/build_app.sh            → build/Estrattore.app + build/Estrattore-1.0.0-universal.zip
#   SKIP_TOOLS=1 ./scripts/build_app.sh   → senza scaricare 7-Zip/RAR (userà quelli di Homebrew)
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP_NAME="Estrattore"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
OUT="$ROOT/build"
APP="$OUT/$APP_NAME.app"

rm -rf "$OUT"
mkdir -p "$OUT"

echo "==> Compilazione arm64"
swift build -c release --triple arm64-apple-macosx13.0 --scratch-path .build/arm64
ARM_BIN="$(swift build -c release --triple arm64-apple-macosx13.0 --scratch-path .build/arm64 --show-bin-path)/$APP_NAME"

echo "==> Compilazione x86_64"
swift build -c release --triple x86_64-apple-macosx13.0 --scratch-path .build/x86_64
X86_BIN="$(swift build -c release --triple x86_64-apple-macosx13.0 --scratch-path .build/x86_64 --show-bin-path)/$APP_NAME"

echo "==> Creazione del bundle"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/bin"
lipo -create "$ARM_BIN" "$X86_BIN" -output "$APP/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> Icona"
"$ROOT/scripts/make_icon.sh" "$APP/Contents/Resources/AppIcon.icns" || echo "    (icona saltata)"

if [[ "${SKIP_TOOLS:-0}" != "1" ]]; then
  echo "==> Motori esterni"
  "$ROOT/scripts/fetch_tools.sh" "$APP/Contents/Resources/bin"
fi

echo "==> Firma ad-hoc"
find "$APP/Contents/Resources/bin" -type f -perm +111 -exec codesign --force --sign - {} \; 2>/dev/null || true
codesign --force --sign - --timestamp=none "$APP"

echo "==> Verifica"
lipo -info "$APP/Contents/MacOS/$APP_NAME"
codesign --verify --verbose=1 "$APP" || true

echo "==> Archivio zip"
ditto -c -k --keepParent "$APP" "$OUT/$APP_NAME-$VERSION-universal.zip"

echo ""
echo "Fatto: $APP"
echo "Per installarla: trascina Estrattore.app in /Applicazioni."
echo "Al primo avvio: clic destro → Apri (l'app è firmata ad-hoc, non notarizzata)."
