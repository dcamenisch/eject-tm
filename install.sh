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

# Spotlight indexing on a backup volume is by far the most common cause of
# failed ejects: mdwrite holds the volume open and dissents the unmount.
# Backups aren't searched via Spotlight anyway, so turning it off is safe.
if mdutil -s "$VOLUME_PATH" 2>/dev/null | grep -q "Indexing enabled"; then
  echo ""
  echo "Spotlight indexing is enabled on $VOLUME_PATH."
  echo "This is the usual reason ejects fail (mdwrite keeps the volume open)."
  read -r -p "Disable indexing on this volume? (needs sudo) [Y/n] " reply || true
  if [[ ! $reply =~ ^[Nn]$ ]]; then
    if sudo mdutil -i off -d "$VOLUME_PATH" && sudo mdutil -X "$VOLUME_PATH"; then
      echo "Indexing disabled and existing index removed."
    else
      echo "Could not disable indexing; ejects may still fail." >&2
    fi
  fi
fi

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
