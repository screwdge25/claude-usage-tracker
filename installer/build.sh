#!/usr/bin/env bash
# Builds dist/ClaudeUsageTracker-Setup.exe from the files in this repository (needs Go 1.21+).
set -euo pipefail
cd "$(dirname "$0")"
rm -rf payload && mkdir -p payload ../dist
for f in collect.ps1 widget.ps1 tokens.ps1 activity.ps1 install.ps1 uninstall.ps1 install-widget.ps1 uninstall-widget.ps1 \
         install-tokens.ps1 uninstall-tokens.ps1 make-shortcuts.ps1 refresh.ps1 handle-url.ps1 install-refresh.ps1 uninstall-refresh.ps1 common.js dashboard.html wrapped.html README.md LICENSE icon.ico icon.png; do
  cp "../$f" "payload/$f"
done
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags="-s -w -H=windowsgui" -o ../dist/ClaudeUsageTracker-Setup.exe .
(cd ../dist && sha256sum ClaudeUsageTracker-Setup.exe | tee ClaudeUsageTracker-Setup.exe.sha256)
