#!/usr/bin/env bash
# Builds the app and packs it as the .ipk file a TV installs.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
npm run build
mkdir -p release
rm -f release/*.ipk
npx ares-package --no-minify -o release dist
ls -l release/*.ipk
