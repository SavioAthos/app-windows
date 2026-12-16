#!/usr/bin/env bash
# Genera AppIcon.icns disegnando l'icona con Swift/AppKit (nessun file immagine necessario).
set -euo pipefail
OUT="${1:?percorso .icns}"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cat > "$WORK/icon.swift" <<'SWIFT'
import AppKit
let size = CGFloat(1024)
let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()
let rect = NSRect(x: 80, y: 80, width: size - 160, height: size - 160)
let path = NSBezierPath(roundedRect: rect, xRadius: 190, yRadius: 190)
NSGradient(colors: [NSColor(calibratedRed: 0.33, green: 0.20, blue: 0.85, alpha: 1),
                    NSColor(calibratedRed: 0.10, green: 0.62, blue: 0.90, alpha: 1),
                    NSColor(calibratedRed: 0.20, green: 0.88, blue: 0.62, alpha: 1)])!.draw(in: path, angle: -45)
NSColor(white: 1, alpha: 0.18).setFill()
NSBezierPath(roundedRect: rect.insetBy(dx: 120, dy: 120), xRadius: 90, yRadius: 90).fill()
if let sym = NSImage(systemSymbolName: "archivebox.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(.init(pointSize: 420, weight: .semibold)) {
    let tinted = NSImage(size: sym.size, flipped: false) { r in
        sym.draw(in: r); NSColor.white.set(); r.fill(using: .sourceAtop); return true
    }
    let s = tinted.size
    tinted.draw(in: NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2, width: s.width, height: s.height))
}
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
SWIFT
swift "$WORK/icon.swift" "$WORK/icon.png"
mkdir -p "$WORK/AppIcon.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s "$WORK/icon.png" --out "$WORK/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$WORK/icon.png" --out "$WORK/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$WORK/AppIcon.iconset" -o "$OUT"
