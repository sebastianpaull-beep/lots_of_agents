#!/bin/bash
# Lots of Agents clone update watcher (user level, no root).
#
# Why: a cloned bundle (Grok Bot, ChatGPT, Claude, Cursor) cannot update itself; its updater
# is disabled on purpose. It only rebuilds from the official app when it is opened through its
# launcher while not running. Clones that run all the time (login items, keep-alive) therefore
# stay on the old version after the official app updates, and an app that enforces a minimum
# version then blocks with "couldn't install update". An Electron self-relaunch also bypasses
# the launcher (it starts Contents/MacOS/<real binary> directly), so it never rebuilds either.
#
# What: for every clone in ~/Applications whose recorded source version differs from the
# official app and that is running, quit it cleanly (never kill), reopen it through Launch Services so the launcher
# rebuilds it, verify the new version, one clone at a time with a pause in between.
#
# Modes (LOA_WATCH_MODE): auto   = refresh without asking (unattended server)
#                         ask    = dialog "Refresh now / Later" per run (default; laptop)
#                         notify = notification only, change nothing
#                         dryrun = log what would happen
# LOA_WATCH_LAST: clone app name refreshed last (e.g. "Grok Bot Work"), default none.
# LOA_WATCH_PAUSE_S: seconds between clones (default 60). Pause file: ~/.lotsofagents-watch-pause
# Log: ~/Library/Logs/LotsOfAgents/update-watcher.log; launcher stderr of each reopen in
#      ~/Library/Logs/LotsOfAgents/<clone>.reopen.err; the launcher also writes launcher.log.
set -u
MODE="${LOA_WATCH_MODE:-ask}"
LAST="${LOA_WATCH_LAST:-}"
PAUSE_S="${LOA_WATCH_PAUSE_S:-60}"
APPS_DIR="${LOA_WATCH_APPS_DIR:-$HOME/Applications}"
LOGDIR="$HOME/Library/Logs/LotsOfAgents"; mkdir -p "$LOGDIR"
LOG="$LOGDIR/update-watcher.log"
log(){ echo "$(date '+%F %T') $*" >> "$LOG"; }
[ -f "$HOME/.lotsofagents-watch-pause" ] && exit 0
LOCK="$LOGDIR/.update-watcher.lock"
mkdir "$LOCK" 2>/dev/null || { [ -n "$(find "$LOCK" -mmin +30 2>/dev/null)" ] && rm -rf "$LOCK" && mkdir "$LOCK" || exit 0; }
trap 'rm -rf "$LOCK"' EXIT

pl(){ /usr/bin/plutil -extract "$2" raw "$1/Contents/Info.plist" 2>/dev/null; }
stamp(){ echo "$(pl "$1" CFBundleShortVersionString) ($(pl "$1" CFBundleVersion))"; }
running(){ /bin/ps -axo comm= | /usr/bin/grep -Fxq "$1/Contents/MacOS/$(pl "$1" TwoCursorsRealExecutable)"; }

# Collect stale clones, LAST at the end.
stale=(); last_item=""
for app in "$APPS_DIR"/*.app; do
  [ -d "$app" ] || continue
  src="$(pl "$app" TwoCursorsSourceApp)"; [ -n "$src" ] && [ -d "$src" ] || continue
  have="$(pl "$app" TwoCursorsSourceVersion)"; want="$(stamp "$src")"
  [ "$have" = "$want" ] && continue
  # A clone that is not running rebuilds itself the next time it is opened.
  running "$app" || continue
  # The official app may be mid-update; only act once its signature verifies.
  /usr/bin/codesign --verify --strict "$src" 2>/dev/null || { log "skip: $src does not verify yet (updating?)"; exit 0; }
  if [ "$(basename "$app" .app)" = "$LAST" ]; then last_item="$app"; else stale+=("$app"); fi
done
[ -n "$last_item" ] && stale+=("$last_item")
[ ${#stale[@]} -eq 0 ] && exit 0

# Untrusted self-signed identity: macOS privacy grants are then tied to the cdhash and lost on
# every rebuild (1 Dec 2026). Warn so the grants can be re-given; trust the certificate once.
ident="$(/usr/bin/defaults read app.lotsofagents.macos SignIdentity 2>/dev/null)"
if [ -n "$ident" ] && ! /usr/bin/security find-identity -v -p codesigning 2>/dev/null | /usr/bin/grep -Fq "\"$ident\""; then
  log "WARNING: \"$ident\" is not trusted for code signing; privacy grants will need re-granting after this refresh"
fi
names="$(for a in "${stale[@]}"; do basename "$a" .app; done | paste -sd, - | sed 's/,/, /g')"
case "$MODE" in
  dryrun) log "dry run: stale: $names"; exit 0 ;;
  notify)
    /usr/bin/osascript -e "display notification \"Quit and reopen: $names\" with title \"Lots of Agents: clones need the new version\"" 2>/dev/null
    log "notified: $names"; exit 0 ;;
  ask)
    ans="$(/usr/bin/osascript -e "with timeout of 300 seconds" -e "display dialog \"The official app was updated. These copies still run the old version: $names. Refresh them now? Each one quits and reopens (about a minute each).\" buttons {\"Later\", \"Refresh now\"} default button \"Refresh now\" with title \"Lots of Agents\" giving up after 240" -e "end timeout" 2>/dev/null)"
    case "$ans" in *"Refresh now"*) log "user chose refresh: $names" ;; *) log "user chose later or no answer: $names"; exit 0 ;; esac ;;
  auto) log "auto refresh: $names" ;;
  *) log "unknown LOA_WATCH_MODE=$MODE"; exit 1 ;;
esac

first=1
for app in "${stale[@]}"; do
  name="$(basename "$app" .app)"; id="$(pl "$app" CFBundleIdentifier)"
  [ $first = 1 ] || sleep "$PAUSE_S"; first=0
  /usr/bin/osascript -e 'with timeout of 30 seconds' -e "tell application id \"$id\" to quit" -e 'end timeout' >/dev/null 2>&1
  for _ in $(seq 1 45); do running "$app" || break; sleep 2; done
  if running "$app"; then log "$name: did not quit within 90 s, left as is (never killed)"; continue; fi
  err="$LOGDIR/$name.reopen.err"; : > "$err"
  /usr/bin/open -g -j --stderr "$err" --stdout "$err" -a "$app"
  for _ in $(seq 1 30); do [ "$(pl "$app" TwoCursorsSourceVersion)" = "$(stamp "$(pl "$app" TwoCursorsSourceApp)")" ] && break; sleep 2; done
  now="$(pl "$app" TwoCursorsSourceVersion)"
  if [ "$now" = "$(stamp "$(pl "$app" TwoCursorsSourceApp)")" ]; then
    log "$name: refreshed to $now"
  else
    log "$name: still $now after reopen; see $LOGDIR/launcher.log and $name.reopen.err"
    /usr/bin/osascript -e "display notification \"$name is still on $now. See ~/Library/Logs/LotsOfAgents.\" with title \"Lots of Agents: refresh failed\"" 2>/dev/null
  fi
done
exit 0
