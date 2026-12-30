#!/bin/bash
# Called by launchd when the Time Machine plist changes

LOG=~/Library/Logs/eject-tm.log
VOLUME="__VOLUME__"

SETTLE_SECS=20      # let backupd finish up after Running flips to 0
MAX_ATTEMPTS=20     # 20 x 30s = ~10 min of polite retries
RETRY_SECS=30
FORCE_FALLBACK=1    # force-unmount as a last resort if all retries fail
DISKUTIL_TIMEOUT=120 # give up on a diskutil call that hangs this long

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }

# The agent fires on every plist write, so keep the log bounded
if [[ -f "$LOG" && $(stat -f%z "$LOG") -gt 1048576 ]]; then
  tail -n 500 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
fi

backup_running() { tmutil status 2>/dev/null | grep -q 'Running = 1'; }

# Ask the kernel's mount table, not diskutil: this runs on every plist write,
# and each diskutil call opens a session in storagekitd, which can run out of
# threads and then hang every disk command on the system.
mounted() { mount | grep -qF " on $VOLUME ("; }

# diskutil with a time limit (macOS has no `timeout`). Exits 142 (128+SIGALRM)
# if the call was still hanging when the limit ran out.
du_limited() { perl -e 'alarm shift; exec @ARGV or exit 127' "$DISKUTIL_TIMEOUT" diskutil "$@"; }

notify() {
  osascript -e "display notification \"$1\" with title \"Time Machine\" subtitle \"$2\"" &>/dev/null
}

mounted || { log "Disk not mounted, nothing to do."; exit 0; }
backup_running && { log "Backup still running, skipping."; exit 0; }

# The plist is written the moment Running flips to 0, but backupd still holds
# the disk for a while. Wait, then confirm the backup really is done.
sleep "$SETTLE_SECS"
backup_running && { log "Backup restarted during settle, skipping."; exit 0; }
mounted || { log "Disk already unmounted during settle, nothing to do."; exit 0; }

log "Backup complete. Ejecting $VOLUME..."

for ((i = 1; i <= MAX_ATTEMPTS; i++)); do
  du_limited eject "$VOLUME" >> "$LOG" 2>&1
  status=$?
  if (( status == 0 )); then
    log "Ejected successfully (attempt $i)."
    notify "$VOLUME ejected after Time Machine backup" "Disk ejected"
    exit 0
  fi

  # A hang means the disk service is stuck. Retrying only piles up more
  # requests, so stop here.
  if (( status == 142 )) && mounted; then
    log "diskutil did not respond within ${DISKUTIL_TIMEOUT}s, giving up. Try: sudo killall -9 storagekitd"
    notify "macOS disk service is not responding, see ~/Library/Logs/eject-tm.log" "Eject failed"
    exit 1
  fi

  # Bail out rather than fight a backup that has started again
  if backup_running; then
    log "Backup started again during retries, aborting eject."
    exit 0
  fi
  if ! mounted; then
    log "Disk disappeared during retries, nothing more to do."
    exit 0
  fi

  if (( i < MAX_ATTEMPTS )); then
    log "Eject attempt $i failed, retrying in ${RETRY_SECS}s..."
    sleep "$RETRY_SECS"
  fi
done

log "Failed to eject after $MAX_ATTEMPTS attempts."

# Last resort: force the unmount. The usual dissenter is Spotlight's mdwrite,
# which can hold a volume open indefinitely. APFS is journalled, so a forced
# unmount of an idle backup volume is safe; only the Spotlight index may need
# rebuilding. Run `mdutil -i off -d` on the volume to avoid needing this.
if (( FORCE_FALLBACK )); then
  WHOLE=$(du_limited info "$VOLUME" 2>/dev/null | awk -F': *' '/Part of Whole/ {print $2}' | tr -d '[:space:]')
  if [[ -n "$WHOLE" ]]; then
    log "Trying forced unmount of $WHOLE..."
    if du_limited unmountDisk force "$WHOLE" >> "$LOG" 2>&1 && du_limited eject "$WHOLE" >> "$LOG" 2>&1; then
      log "Ejected successfully (forced)."
      notify "$VOLUME force-ejected after Time Machine backup" "Disk ejected"
      exit 0
    fi
    log "Forced unmount failed too."
  else
    log "Could not resolve whole disk for $VOLUME, skipping forced unmount."
  fi
fi

notify "Could not eject $VOLUME — see ~/Library/Logs/eject-tm.log" "Eject failed"
exit 1
