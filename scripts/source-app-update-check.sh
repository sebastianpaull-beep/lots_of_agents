#!/bin/bash
# Daily update check for the official app the clones are built from (user level, no root).
#
# Why: on an unattended Mac the official app (/Applications/Grok Bot.app) is not kept running,
# so its own updater (Squirrel/ShipIt) only checks for updates when someone opens it. This opens
# it in the background, gives the updater time to check and download, then quits it gracefully
# (never kills) so ShipIt installs the update on quit. The clone update watcher
# (clone-update-watcher.sh) then sees the new version and refreshes the running clones.
#
# Needs: the app's folder writable by this user (server: /Applications ACL for claudia, 8 Dec
# 2026), otherwise ShipIt asks for an administrator in a dialog and nothing installs.
# Skips (and never quits) the app if it is already running. Pause: ~/.lotsofagents-watch-pause
# Env: LOA_SOURCE_APP (default /Applications/Grok Bot.app), LOA_SOURCE_WAIT_S (default 300).
# Log: ~/Library/Logs/LotsOfAgents/update-watcher.log (same log as the clone watcher).
set -u
APP="${LOA_SOURCE_APP:-/Applications/Grok Bot.app}"
WAIT_S="${LOA_SOURCE_WAIT_S:-300}"
LOGDIR="$HOME/Library/Logs/LotsOfAgents"; mkdir -p "$LOGDIR"
LOG="$LOGDIR/update-watcher.log"
log(){ echo "$(date '+%F %T') source check: $*" >> "$LOG"; }
[ -f "$HOME/.lotsofagents-watch-pause" ] && { log "paused, skipped"; exit 0; }
[ -d "$APP" ] || { log "$APP not installed, skipped"; exit 0; }
pl(){ /usr/bin/plutil -extract "$1" raw "$APP/Contents/Info.plist" 2>/dev/null; }
exe="$APP/Contents/MacOS/$(pl CFBundleExecutable)"
id="$(pl CFBundleIdentifier)"
running(){ /bin/ps -axo comm= | /usr/bin/grep -Fxq "$exe"; }
if running; then log "$(basename "$APP" .app) already running, skipped (left running)"; exit 0; fi
before="$(pl CFBundleShortVersionString)"
err="$LOGDIR/source-app.err"; : > "$err"
# A clone's environment would point the app at that clone's data folder (single-instance lock).
env -u SAND_USER_DATA_DIR /usr/bin/open -g -j --stderr "$err" --stdout "$err" -a "$APP" \
  || { log "open failed for $APP"; exit 1; }
log "opened $(basename "$APP" .app) $before, waiting up to ${WAIT_S}s for the updater"
downloaded=0
sleep 15   # let the app start before checking that it still runs
for _ in $(seq 1 $((WAIT_S / 5))); do
  if /usr/bin/grep -q "Download completed" "$err" 2>/dev/null; then downloaded=1; break; fi
  running || break
  sleep 5
done
[ $downloaded = 1 ] && { log "update downloaded"; sleep 20; }
if running; then
  /usr/bin/osascript -e 'with timeout of 30 seconds' -e "tell application id \"$id\" to quit" -e 'end timeout' >/dev/null 2>&1
  for _ in $(seq 1 30); do running || break; sleep 2; done
  running && { log "did not quit within 60 s, left running (never killed)"; exit 0; }
else
  log "app exited by itself during the wait"
fi
# ShipIt installs after the quit; give it time, then report the version.
if [ $downloaded = 1 ]; then
  for _ in $(seq 1 36); do [ "$(pl CFBundleShortVersionString)" != "$before" ] && break; sleep 5; done
  /bin/ps -axo comm= | /usr/bin/grep -q SecurityAgent && log "WARNING: an administrator dialog is open (app folder not writable?)"
fi
after="$(pl CFBundleShortVersionString)"
if [ "$after" != "$before" ]; then log "updated $before -> $after; the clone watcher refreshes the clones"
elif [ $downloaded = 1 ]; then log "downloaded but still $before after quit; see ~/Library/Caches/$id.ShipIt"
else log "no update (still $before), quit cleanly"; fi
exit 0
