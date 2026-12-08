#!/bin/bash
# Installs the daily official-app update check as a user LaunchAgent (no root).
# Usage: install-source-update-check.sh [HH:MM]   (default 05:00; avoid the 03:00 backup slot)
# Uninstall: launchctl bootout gui/$(id -u)/app.lotsofagents.source-update-check;
#            rm ~/Library/LaunchAgents/app.lotsofagents.source-update-check.plist ~/.lotsofagents/source-app-update-check.sh
set -euo pipefail
AT="${1:-05:00}"; H=$((10#${AT%%:*})); M=$((10#${AT##*:}))
here="$(cd "$(dirname "$0")" && pwd)"
dest="$HOME/.lotsofagents/source-app-update-check.sh"
label=app.lotsofagents.source-update-check
plist="$HOME/Library/LaunchAgents/$label.plist"
mkdir -p "$(dirname "$dest")" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs/LotsOfAgents"
install -m 755 "$here/source-app-update-check.sh" "$dest"
cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$dest</string></array>
  <key>StartCalendarInterval</key><dict><key>Hour</key><integer>$H</integer><key>Minute</key><integer>$M</integer></dict>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/LotsOfAgents/update-watcher.out</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/LotsOfAgents/update-watcher.out</string>
</dict></plist>
PLIST
plutil -lint "$plist" >/dev/null
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$plist"
printf 'installed %s (daily at %02d:%02d)\n' "$label" "$H" "$M"
