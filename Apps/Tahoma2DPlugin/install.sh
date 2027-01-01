#!/usr/bin/env bash
# Links the InkWand Tahoma2D bridge into a place the server can reach.
#
# Tahoma2D has no Python/D-Bus plugin API, so the "plugin" is an external
# Python bridge that speaks the InkWand JSON protocol on TCP and drives
# Tahoma2D via xdotool key injection on the Tahoma2D window.
#
# Nothing is copied: the repository stays the single source of truth.
set -euo pipefail

script="${BASH_SOURCE[0]}"
if resolved="$(readlink -f "$script" 2>/dev/null)"; then
    script="$resolved"
fi
here="$(cd "$(dirname "$script")" && pwd)"

target="${XDG_DATA_HOME:-$HOME/.local/share}/inkwand"

mkdir -p "$target"

ln -sfn "$here/tahoma2d_bridge.py" "$target/tahoma2d_bridge.py"
ln -sf "$here/tahoma2d_bridge.desktop" "$target/tahoma2d_bridge.desktop" 2>/dev/null || true

# Dependency check
if ! command -v xdotool >/dev/null 2>&1; then
    echo "Warning: xdotool is not installed. The bridge needs it to drive Tahoma2D."
    echo "  Arch: sudo pacman -S xdotool"
    echo "  Debian/Ubuntu: sudo apt install xdotool"
fi

echo "InkWand Tahoma2D bridge linked:"
echo "  $target/tahoma2d_bridge.py"
echo
echo "Next: start the bridge with"
echo "  python3 $target/tahoma2d_bridge.py"
echo "or let the InkWand server start it. The bridge listens on"
echo "  127.0.0.1:${INKWAND_TAHOMA2D_BRIDGE_PORT:-24820}"
