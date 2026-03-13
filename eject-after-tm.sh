#!/bin/bash
# Called by launchd when TM plist changes

LOG=~/Library/Logs/eject-tm.log
VOLUME="__VOLUME__"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }

# Check if disk is even mounted
if ! diskutil info "$VOLUME" &>/dev/null; then
  log "Disk not mounted, nothing to do."
  exit 0
fi

# Wait for backup to actually finish (plist can update mid-backup too)
running=$(tmutil status | tail -n +2 | plutil -convert json -o - -- - | python3 -c "import sys,json; print(json.load(sys.stdin)['Running'])")
if [[ "$running" != "0" ]]; then
  log "Backup still running (Running=$running), skipping."
  exit 0
fi

log "Backup complete. Ejecting $VOLUME..."

# Retry up to 3 times (Spotlight may be indexing)
for i in 1 2 3; do
  if diskutil eject "$VOLUME" >> "$LOG" 2>&1; then
    log "Ejected successfully."
    osascript -e "display notification \"$VOLUME ejected after Time Machine backup\" with title \"Time Machine\" subtitle \"Disk ejected\""
    exit 0
  fi
  log "Eject attempt $i failed, retrying in 10s..."
  sleep 10
done

log "Failed to eject after 3 attempts."
osascript -e "display notification \"Could not eject $VOLUME — check if files are in use\" with title \"Time Machine\" subtitle \"Eject failed\""
exit 1
