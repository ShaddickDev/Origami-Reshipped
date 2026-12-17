#!/usr/bin/env bash
# Build Origami against the patched Ship GPU runtime (premultiplied-alpha
# swapchain + app_id "origami") kept in ~/.local/share/origami-xdg/ship.
set -euo pipefail
cd "$(dirname "$0")"
SHIP_DATA_DIR="$HOME/.local/share/origami-xdg/ship" ship --appname origami-ship build apps/book@live --program App.main -o bin/origami
ship build apps/book@live --program KamiD.kami --release -o bin/kami
