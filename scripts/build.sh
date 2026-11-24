#!/usr/bin/env bash
# Build the 3 apps (user, admin, cs) and the deploy folder.  Usage: scripts/build.sh <version>
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -c "import PIL" 2>/dev/null || pip install -q pillow || pip3 install -q --user pillow
VER="${1:?usage: scripts/build.sh 3.9.21}"
python3 tools/build_pwa.py src/index.html dist "$VER"
rm -rf deploy_out && cp -r dist deploy_out
cp deploy/_redirects deploy/assetlinks.json deploy_out/
mkdir -p deploy_out/.well-known && cp deploy/assetlinks.json deploy_out/.well-known/
python3 tools/pack.py dist/index.html deploy_out/index.html
echo "ready: deploy_out/ (upload to Cloudflare Pages, or let CI do it)"
