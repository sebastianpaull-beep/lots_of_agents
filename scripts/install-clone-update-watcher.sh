#!/bin/bash
# Installs the clone update watcher as a user LaunchAgent (no root).
# Usage: install-clone-update-watcher.sh [auto|ask|notify|dryrun] [last clone name]
#   e.g. server:  install-clone-update-watcher.sh auto "Grok Bot Work"
#        laptop:  install-clone-update-watcher.sh ask
# Runs when the official app's Info.plist changes, plus every 15 minutes as a fallback.
# Uninstall: launchctl bootout gui/$(id -u)/app.lotsofagents.update-watcher;
#            rm ~/Library/LaunchAgents/app.lotsofagents.update-watcher.plist ~/.lotsofagents/clone-update-watcher.sh
set -euo pipefail
MODE="${1:-ask}"; LAST="${2:-}"
SOURCE_APP="${LOA_WATCH_SOURCE_APP:-/Applications/Grok Bot.app}"
here="$(cd "$(dirname "$0")" && pwd)"
dest="$HOME/.lotsofagents/clone-update-watcher.sh"
plist="$HOME/Library/LaunchAgents/app.lotsofagents.update-watcher.plist"
label=app.lotsofagents.update-watcher
mkdir -p "$(dirname "$dest")" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs/LotsOfAgents"
install -m 755 "$here/clone-update-watcher.sh" "$dest"
cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$dest</string></array>
  <key>EnvironmentVariables</key><dict>
    <key>LOA_WATCH_MODE</key><string>$MODE</string>
    <key>LOA_WATCH_LAST</key><string>$LAST</string>
  </dict>
  <key>WatchPaths</key><array><string>$SOURCE_APP/Contents/Info.plist</string></array>
  <key>StartInterval</key><integer>900</integer>
  <key>RunAtLoad</key><true/>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/LotsOfAgents/update-watcher.out</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/LotsOfAgents/update-watcher.out</string>
</dict></plist>
PLIST
plutil -lint "$plist" >/dev/null
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "installed $label (mode $MODE${LAST:+, last: $LAST})"
