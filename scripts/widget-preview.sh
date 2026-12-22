#!/bin/bash
# Render the two widget sizes with synthetic data, without reading account files.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

BUILD="${PREVIEW_BUILD_DIR:-$HOME/Library/Caches/AIprogress/widget-preview}"
mkdir -p "$BUILD"
BUILD="$(mktemp -d "$BUILD/preview.XXXXXX")"
trap 'rm -rf -- "$BUILD"' EXIT

core_sources=()
while IFS= read -r file; do core_sources+=("$file"); done < <(find Sources/QuotaCore -name '*.swift' | sort)

echo "==> 编译小组件预览宿主"
swiftc \
  -Onone -parse-as-library \
  -target "$(uname -m)-apple-macosx14.0" \
  -o "$BUILD/WidgetPreview" \
  "${core_sources[@]}" \
  Widget/QuotaWidget.swift Widget/WidgetRendering.swift Widget/PlanWidget.swift \
  scripts/WidgetPreview/main.swift

out="${1:-$ROOT/docs/images/widget-preview.png}"
mkdir -p "$(dirname "$out")" "$BUILD/mock-home"
HOME="$BUILD/mock-home" CFFIXED_USER_HOME="$BUILD/mock-home" "$BUILD/WidgetPreview" "$out"
