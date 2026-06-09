#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLIST_NAME="com.dcamenisch.eject-tm.plist"
LAUNCH_AGENTS="$HOME/Library/LaunchAgents"
INSTALLED_SCRIPT="$HOME/Library/Scripts/eject-after-tm.sh"
LOG="$HOME/Library/Logs/eject-tm.log"

# Let the user pick a mounted volume
echo "Select the volume to eject after Time Machine backups:"
echo ""
shopt -s nullglob
volumes=(/Volumes/*)
shopt -u nullglob

if [[ ${#volumes[@]} -eq 0 ]]; then
  echo "No volumes mounted under /Volumes. Mount your backup disk and re-run." >&2
  exit 1
fi

PS3=$'\n''Enter a number: '
select VOLUME_PATH in "${volumes[@]}"; do
  [[ -n "$VOLUME_PATH" ]] && break
  echo "Invalid selection, try again."
done

echo ""
echo "Installing eject-after-tm for volume: $VOLUME_PATH"

# Escape a string for safe use as a sed replacement (handles \, &, and |)
sed_escape() { printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g'; }

# Install script with volume substituted
mkdir -p "$(dirname "$INSTALLED_SCRIPT")"
sed "s|__VOLUME__|$(sed_escape "$VOLUME_PATH")|g" "$SCRIPT_DIR/eject-after-tm.sh" > "$INSTALLED_SCRIPT"
chmod +x "$INSTALLED_SCRIPT"

# Install plist with all paths substituted
mkdir -p "$LAUNCH_AGENTS"
sed -e "s|__INSTALLED_SCRIPT__|$(sed_escape "$INSTALLED_SCRIPT")|g" \
    -e "s|__LOG__|$(sed_escape "$LOG")|g" \
    "$SCRIPT_DIR/$PLIST_NAME" > "$LAUNCH_AGENTS/$PLIST_NAME"

# Reload cleanly so re-running install.sh upgrades in place
launchctl bootout "gui/$(id -u)" "$LAUNCH_AGENTS/$PLIST_NAME" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$LAUNCH_AGENTS/$PLIST_NAME"

echo "Done. Agent loaded."
echo "Script: $INSTALLED_SCRIPT"
echo "Log:    $LOG"
echo ""
echo "Verify with: launchctl list | grep eject-tm"
