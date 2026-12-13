#!/usr/bin/env bash
# Regenerates the snapshot PNGs and copies them to docs/review/ for a human look (5.12 item 13).
set -euo pipefail
cd "$(dirname "$0")/../app"
flutter test test/golden_test.dart --update-goldens
mkdir -p ../docs/review
cp test/goldens/*.png ../docs/review/
echo "exported $(ls test/goldens/*.png | wc -l) screenshots to docs/review/"
