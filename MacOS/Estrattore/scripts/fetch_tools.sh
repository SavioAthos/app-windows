#!/usr/bin/env bash
# Scarica i motori esterni ufficiali e li rende universali (arm64 + x86_64).
# Uso: scripts/fetch_tools.sh <cartella-destinazione>
set -uo pipefail
DEST="${1:?cartella di destinazione}"
mkdir -p "$DEST"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

SEVENZIP_VER="${SEVENZIP_VER:-2606}"   # 7-Zip 26.06
SEVENZIP_TAG="${SEVENZIP_TAG:-26.06}"
RAR_VER="${RAR_VER:-723}"              # RAR 7.23

universal() { # universal <out> <bin-arm64> <bin-x86_64>
  local out="$1" a="$2" b="$3"
  if [[ -f "$a" && -f "$b" ]]; then
    if lipo -info "$a" | grep -q "x86_64" && lipo -info "$a" | grep -q "arm64"; then cp "$a" "$out"
    else lipo -create "$a" "$b" -output "$out"; fi
  elif [[ -f "$a" ]]; then cp "$a" "$out"
  elif [[ -f "$b" ]]; then cp "$b" "$out"
  else return 1; fi
  chmod +x "$out"
}

echo "==> 7-Zip $SEVENZIP_TAG"
mkdir -p "$WORK/7z-arm" "$WORK/7z-x64"
if curl -fsSL "https://github.com/ip7z/7zip/releases/download/$SEVENZIP_TAG/7z$SEVENZIP_VER-mac.tar.xz" -o "$WORK/7z.tar.xz"; then
  tar -xf "$WORK/7z.tar.xz" -C "$WORK/7z-arm"
fi
if curl -fsSL "https://github.com/ip7z/7zip/releases/download/$SEVENZIP_TAG/7z$SEVENZIP_VER-mac-x64.tar.xz" -o "$WORK/7z-x64.tar.xz"; then
  tar -xf "$WORK/7z-x64.tar.xz" -C "$WORK/7z-x64"
fi
if universal "$DEST/7zz" "$WORK/7z-arm/7zz" "$WORK/7z-x64/7zz"; then
  echo "    7zz: $(lipo -archs "$DEST/7zz")"
else
  echo "    ATTENZIONE: 7-Zip non scaricato. L'app userà 7zz di Homebrew se presente (brew install sevenzip)."
fi

echo "==> RAR/UnRAR $RAR_VER"
mkdir -p "$WORK/rar-arm" "$WORK/rar-x64"
curl -fsSL "https://www.rarlab.com/rar/rarmacos-arm-$RAR_VER.tar.gz" -o "$WORK/rar-arm.tgz" && tar -xzf "$WORK/rar-arm.tgz" -C "$WORK/rar-arm"
curl -fsSL "https://www.rarlab.com/rar/rarmacos-x64-$RAR_VER.tar.gz" -o "$WORK/rar-x64.tgz" && tar -xzf "$WORK/rar-x64.tgz" -C "$WORK/rar-x64"
for b in rar unrar; do
  if universal "$DEST/$b" "$WORK/rar-arm/rar/$b" "$WORK/rar-x64/rar/$b"; then
    echo "    $b: $(lipo -archs "$DEST/$b")"
  else
    echo "    ATTENZIONE: $b non scaricato. Alternativa: brew install --cask rar"
  fi
done

echo "==> par2: non incluso (dipende da librerie di Homebrew). Installa con: brew install par2"
# Rimuove la quarantena dei binari scaricati
xattr -cr "$DEST" 2>/dev/null || true
exit 0
