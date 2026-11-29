#!/usr/bin/env bash
set -euo pipefail

# Renders artwork/icon_digital_clock.svg into Resources/AppIcon.icns.
# Uses inkscape or rsvg-convert when installed, otherwise QuickLook + sips (built into macOS).

ROOT_DIR="$(cd "$(dirname "$0")"/.. && pwd)"
SRC_SVG="$ROOT_DIR/artwork/icon_digital_clock.svg"
OUT_ICNS="$ROOT_DIR/Resources/AppIcon.icns"

if [[ ! -f "$SRC_SVG" ]]; then
  echo "SVG not found: $SRC_SVG" >&2
  exit 1
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
ICONSET="$WORK_DIR/AppIcon.iconset"
mkdir -p "$ICONSET"

export_png() {
  local size=$1
  local out=$2
  if command -v inkscape >/dev/null 2>&1; then
    inkscape "$SRC_SVG" --export-type=png -w "$size" -h "$size" -o "$out" >/dev/null 2>&1
    return
  fi
  if command -v rsvg-convert >/dev/null 2>&1; then
    rsvg-convert -w "$size" -h "$size" "$SRC_SVG" -o "$out"
    return
  fi
  # Fallback: render a 1024px PNG once with QuickLook, then downscale with sips.
  local base_png="$WORK_DIR/base.png"
  if [[ ! -f "$base_png" ]]; then
    qlmanage -t -s 1024 -o "$WORK_DIR" "$SRC_SVG" >/dev/null 2>&1 || true
    mv "$WORK_DIR/$(basename "$SRC_SVG").png" "$base_png" 2>/dev/null || {
      echo "No SVG rasterizer found (need inkscape, rsvg-convert, or QuickLook+sips)." >&2
      exit 2
    }
  fi
  sips -s format png -z "$size" "$size" "$base_png" --out "$out" >/dev/null
}

for size in 16 32 128 256 512; do
  export_png "$size" "$ICONSET/icon_${size}x${size}.png"
  export_png "$((size * 2))" "$ICONSET/icon_${size}x${size}@2x.png"
done

iconutil -c icns "$ICONSET" -o "$OUT_ICNS"
echo "Wrote $OUT_ICNS"
