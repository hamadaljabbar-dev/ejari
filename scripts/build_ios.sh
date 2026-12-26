#!/usr/bin/env bash
# Web files for the App Store build: the customer app only (no admin / cs / tech panels), into dist-ios/.
set -euo pipefail
cd "$(dirname "$0")/.."
bash scripts/build.sh
rm -rf dist-ios && cp -r dist dist-ios
rm -rf dist-ios/admin dist-ios/cs dist-ios/tech dist-ios/sw.js dist-ios/README.txt
rm -f dist-ios/icons/admin-* dist-ios/icons/cs-* dist-ios/icons/tech-* dist-ios/icons/splash-*
sed -i.bak -E 's#<link rel="apple-touch-startup-image"[^>]*>##g' dist-ios/index.html && rm -f dist-ios/index.html.bak
echo "ready: dist-ios/"
