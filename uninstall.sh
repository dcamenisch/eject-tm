#!/bin/bash

PLIST_NAME="com.dcamenisch.eject-tm.plist"
LAUNCH_AGENTS="$HOME/Library/LaunchAgents"

echo "Uninstalling eject-after-tm..."

launchctl bootout "gui/$(id -u)" "$LAUNCH_AGENTS/$PLIST_NAME" 2>/dev/null && echo "Agent unloaded." || echo "Agent was not loaded."
rm -f "$LAUNCH_AGENTS/$PLIST_NAME" && echo "Plist removed."

echo "Done."
