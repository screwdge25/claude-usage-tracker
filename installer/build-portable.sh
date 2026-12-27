#!/usr/bin/env bash
# Builds dist/ClaudeUsageTracker-portable.zip: the same scripts, unzip anywhere, right-click portable-setup.ps1 > Run with PowerShell.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist; rm -rf dist/portable-tmp dist/ClaudeUsageTracker-portable.zip
d=dist/portable-tmp/ClaudeUsageTracker; mkdir -p "$d"
cp collect.ps1 widget.ps1 tokens.ps1 activity.ps1 install.ps1 uninstall.ps1 install-widget.ps1 uninstall-widget.ps1 \
   install-tokens.ps1 uninstall-tokens.ps1 refresh.ps1 handle-url.ps1 install-refresh.ps1 uninstall-refresh.ps1 common.js dashboard.html wrapped.html icon.ico icon.png \
   portable-setup.ps1 portable-remove.ps1 README.md LICENSE "$d/"
(cd dist/portable-tmp && python3 -c "
import zipfile,os
z=zipfile.ZipFile('../ClaudeUsageTracker-portable.zip','w',zipfile.ZIP_DEFLATED)
for r,_,fs in os.walk('ClaudeUsageTracker'):
    for f in sorted(fs): z.write(os.path.join(r,f))
z.close()")
rm -rf dist/portable-tmp
(cd dist && sha256sum ClaudeUsageTracker-portable.zip | tee ClaudeUsageTracker-portable.zip.sha256)
