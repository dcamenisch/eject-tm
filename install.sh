#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLIST_NAME="com.dcamenisch.eject-tm.plist"
LAUNCH_AGENTS="$HOME/Library/LaunchAgents"
INSTALLED_SCRIPT="$HOME/Library/Scripts/eject-after-tm.sh"
LOG="$HOME/Library/Logs/eject-tm.log"

# Prompt for volume name
echo "Mounted volumes under /Volumes:"
ls /Volumes
echo ""
read -rp "Enter the exact volume name to eject (e.g. Danny Backup): " VOLUME_NAME

VOLUME_PATH="/Volumes/$VOLUME_NAME"

echo ""
echo "Installing eject-after-tm for volume: $VOLUME_PATH"

# Install script with volume substituted
mkdir -p "$(dirname "$INSTALLED_SCRIPT")"
sed "s|__VOLUME__|$VOLUME_PATH|g" "$SCRIPT_DIR/eject-after-tm.sh" > "$INSTALLED_SCRIPT"
chmod +x "$INSTALLED_SCRIPT"

# Install plist with all paths substituted
mkdir -p "$LAUNCH_AGENTS"
sed -e "s|__INSTALLED_SCRIPT__|$INSTALLED_SCRIPT|g" \
    -e "s|__LOG__|$LOG|g" \
    "$SCRIPT_DIR/$PLIST_NAME" > "$LAUNCH_AGENTS/$PLIST_NAME"

launchctl bootstrap "gui/$(id -u)" "$LAUNCH_AGENTS/$PLIST_NAME"

echo "Done. Agent loaded."
echo "Script: $INSTALLED_SCRIPT"
echo "Log:    $LOG"
echo ""
echo "Verify with: launchctl list | grep eject-tm"
