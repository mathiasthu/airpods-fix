#!/bin/zsh
# Quits a running copy, moves any previous install into a dated backup folder,
# copies the new build to ~/Applications and starts it.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST="$HOME/Applications/AirPods Fix.app"
BACKUP="$HOME/.config-backups/$(date +%Y-%m-%d)-airpods-fix/previous-app-$(date +%H%M%S)"
pkill -x AirPodsFix || true
sleep 1
if [ -d "$DEST" ]; then
  mkdir -p "$BACKUP"
  mv "$DEST" "$BACKUP/"
  echo "Previous app moved to $BACKUP"
fi
cp -R "dist/AirPods Fix.app" "$DEST"
open "$DEST"
echo "Installed $DEST"
