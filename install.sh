#!/usr/bin/env bash
# Build Origami and install it as a desktop app: binaries in ~/.local/bin,
# an icon, a launcher entry, and kami's systemd user units.
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
install -Dm755 bin/origami "$HOME/.local/bin/origami"
install -Dm755 bin/kami "$HOME/.local/bin/kami"
install -Dm755 desktop/origami-open "$HOME/.local/bin/origami-open"
# The app icon is the book's own front cover, rendered by the book.
install -Dm644 desktop/origami.png "$HOME/.local/share/icons/hicolor/512x512/apps/origami.png"
rm -f "$HOME/.local/share/icons/hicolor/scalable/apps/origami.svg"
install -Dm644 desktop/origami.desktop "$HOME/.local/share/applications/origami.desktop"
mkdir -p "$HOME/.config/systemd/user"
for u in kami.service kami.path kami-sync.service kami-sync.timer; do
  rm -f "$HOME/.config/systemd/user/$u"   # replaces earlier links into this folder
  install -Dm644 "systemd/$u" "$HOME/.config/systemd/user/$u"
done
systemctl --user daemon-reload
systemctl --user enable --now kami.path >/dev/null 2>&1 || systemctl --user reenable --now kami.path
# Hourly, kami checks GitHub for a newer Origami and installs it (kami sync).
systemctl --user enable kami-sync.timer >/dev/null 2>&1 || true
systemctl --user start kami-sync.timer >/dev/null 2>&1 || true
gtk-update-icon-cache -q "$HOME/.local/share/icons/hicolor" 2>/dev/null || true
update-desktop-database -q "$HOME/.local/share/applications" 2>/dev/null || true
echo "Origami installed. Open it from the app launcher (search \"Origami\"); open it again to close it."
