#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get
flutter build web --release --no-wasm-dry-run
python3 scripts/prepare_web_release.py
mkdir -p web_dist
cp -a build/web/. web_dist/
python3 scripts/source_hash.py > web_dist/SOURCE_SHA256
