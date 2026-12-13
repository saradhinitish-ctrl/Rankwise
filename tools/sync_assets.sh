#!/usr/bin/env bash
# Copies the shared generated assets into the Flutter app bundle (Flutter cannot bundle files outside app/).
set -euo pipefail
cd "$(dirname "$0")/.."
cp shared/design/grain.png app/assets/grain.png
mkdir -p app/assets/content
cp shared/content/syllabus.json shared/content/questions.json shared/notifications.json app/assets/content/
