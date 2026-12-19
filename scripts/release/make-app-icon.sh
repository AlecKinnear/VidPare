#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${1:-${ROOT_DIR}/dist/AppIcon.icns}"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}"' EXIT

swift "${ROOT_DIR}/scripts/release/render-app-icon.swift" "${WORKDIR}/icon_1024.png"

ICONSET="${WORKDIR}/AppIcon.iconset"
mkdir -p "${ICONSET}"

copy_size() {
  local pixels="$1"
  local name="$2"
  sips -z "${pixels}" "${pixels}" "${WORKDIR}/icon_1024.png" --out "${ICONSET}/${name}" >/dev/null
}

copy_size 16 icon_16x16.png
copy_size 32 icon_16x16@2x.png
copy_size 32 icon_32x32.png
copy_size 64 icon_32x32@2x.png
copy_size 128 icon_128x128.png
copy_size 256 icon_128x128@2x.png
copy_size 256 icon_256x256.png
copy_size 512 icon_256x256@2x.png
copy_size 512 icon_512x512.png
copy_size 1024 icon_512x512@2x.png

mkdir -p "$(dirname "${OUT}")"
iconutil -c icns "${ICONSET}" -o "${OUT}"
echo "Wrote ${OUT}"
