#!/usr/bin/env bash
# Build the 3 apps (user, admin, cs) and the deploy folder.  Usage: scripts/build.sh [version] (defaults to VER in src/index.html)
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -c "import PIL" 2>/dev/null || pip install -q pillow || pip3 install -q --user pillow
VER="${1:-$(grep -o "VER='[0-9.]*'" src/index.html | head -1 | grep -o "[0-9.]*")}"
[ -n "$VER" ] || { echo "no version"; exit 1; }
SRCV=$(grep -o "VER='[0-9.]*'" src/index.html | head -1 | grep -o "[0-9.]*")
[ "$VER" = "$SRCV" ] || { echo "version mismatch: arg $VER vs src/index.html $SRCV (update VER in src/index.html)"; exit 1; }
echo "version $VER"
python3 tools/build_pwa.py src/index.html dist "$VER"
rm -rf deploy_out && cp -r dist deploy_out
cp deploy/_redirects deploy/_headers deploy/assetlinks.json deploy/get.html deploy/robots.txt deploy/sitemap.xml deploy/llms.txt deploy/ts.html deploy_out/
mkdir -p deploy_out/.well-known && cp deploy/assetlinks.json deploy_out/.well-known/
python3 tools/pack.py dist/index.html deploy_out/index.html
if [ "${TEASER:-0}" = "1" ] || [ -f deploy/teaser.on ]; then python3 scripts/teaser.py deploy_out; fi
echo "ready: deploy_out/ (upload to Cloudflare Pages, or let CI do it)"
