#!/usr/bin/env bash
set -euo pipefail

# Absolute path to this script's location
SCRIPT_ABS_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(dirname "$SCRIPT_ABS_PATH")"

# Project root is parent of script dir (InkWand)
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# Absolute path to Server directory
SERVER_DIR="$PROJECT_DIR/InkWand/Apps/Server"

ROOT_DIR="$PROJECT_DIR"
RELEASE_DIR="$ROOT_DIR/Release-linux-x86_64"
BINARY=".build/release/VectoSlate"

# Build mode (default: install)
INSTALL_MODE="install"
if [ "${1:-}" = "--build-only" ]; then
    INSTALL_MODE="build"
fi

# ============================================================
# 1. USB/iPad Conflict Check BEFORE build
# ============================================================
check_usb_port_conflicts() {
    echo "==> Checking USB/iPad connection status..."

    # Kill any stale iproxy processes first
    pkill -9 iproxy 2>/dev/null || true
    pkill -9 usbmuxd 2>/dev/null || true
    pkill -9 ifuse 2>/dev/null || true

    # Remove stale socket/lock files
    rm -rf /var/run/usbmuxd 2>/dev/null || true
    rm -rf /tmp/usbmuxd* 2>/dev/null || true
    rm -f ~/.usbmuxd.sqlite3 2>/dev/null || true

    # Wait for processes to fully terminate
    sleep 2

    # Check if ports are still in use
    if lsof -i :27015 >/dev/null 2>&1 || lsof -i :27016 >/dev/null 2>&1; then
        echo "⚠️  WARNING: USB proxy ports still in use after cleanup."
        echo "Run manually: pkill -9 iproxy && sleep 2"
        echo "This is informational - the build will continue."
        sleep 1
    fi

    # Check if iPad is detectable
    if command -v lsusb >/dev/null 2>&1; then
        local ipad_detected
        ipad_detected=$(lsusb 2>/dev/null | grep -i "apple.*iphone\|apple.*ipad" || true)
        if [ -n "$ipad_detected" ]; then
            echo "✅ iPad detected on USB bus"
        else
            echo "⚠️  No iPad detected on USB bus (but build continues)"
        fi
    fi
}

check_usb_port_conflicts

# Change to Server directory using absolute path
cd "$SERVER_DIR"

# ============================================================
# 2. Build prerequisites check
# ============================================================
echo "==> Checking Linux build prerequisites..."
missing=0
for tool in swift pkg-config; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Missing: $tool" >&2
        missing=1
    fi
done

# SwiftCrossUI's Linux backend needs GTK3 development headers.
if command -v pkg-config >/dev/null 2>&1 && ! pkg-config --exists gtk+-3.0; then
    echo "Missing: gtk+-3.0 development files (install gtk3 / libgtk-3-dev)" >&2
    missing=1
fi

if [ "$missing" -ne 0 ]; then
    echo "" >&2
    echo "Install prerequisites first, e.g.:" >&2
    echo "  Arch:  sudo pacman -S swift gtk3 libimobiledevice usbmuxd avahi grim" >&2
    echo "  Debian/Ubuntu: sudo apt install swift gtk-3-dev libimobiledevice6 usbmuxd avahi-daemon grim" >&2
    exit 1
fi

# ============================================================
# 3. Build
# ============================================================
echo "==> Building VectoSlate (release)..."
# --product is important: without it SwiftPM also builds WinUIBackend, which
# cannot compile on Linux.
swift build -c release --product VectoSlate

if [ ! -x "$BINARY" ]; then
    echo "Build finished but binary not found at: $BINARY" >&2
    exit 1
fi

# ============================================================
# 4. Copy to Release dir
# ============================================================
echo "==> Copying to $RELEASE_DIR..."
mkdir -p "$RELEASE_DIR"
rm -f "$RELEASE_DIR/VectoSlate"
cp "$BINARY" "$RELEASE_DIR/VectoSlate"
chmod +x "$RELEASE_DIR/VectoSlate"

# ============================================================
# 5. Optional runtime checks
# ============================================================
echo "==> Optional runtime checks..."
if [ ! -e /dev/uinput ]; then
    echo "Warning: /dev/uinput missing. Load it with: sudo modprobe uinput" >&2
fi
if [ ! -r /dev/uinput ] || [ ! -w /dev/uinput ]; then
    echo "Warning: /dev/uinput is not writable. Add your user to the 'input' group or install a udev rule." >&2
fi
if ! command -v grim >/dev/null 2>&1 && ! command -v ffmpeg >/dev/null 2>&1; then
    echo "Warning: neither grim nor ffmpeg found — screen mirroring will not work." >&2
fi
if ! command -v iproxy >/dev/null 2>&1; then
    echo "Warning: iproxy not found — USB mode needs libimobiledevice-tools." >&2
fi
if ! command -v avahi-publish-service >/dev/null 2>&1; then
    echo "Warning: avahi-publish-service not found — Wi-Fi discovery may not work." >&2
fi

# ============================================================
# 6. Restart usbmuxd service
# ============================================================
if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet usbmuxd 2>/dev/null; then
    echo "==> Restarting usbmuxd service..."
    sudo systemctl restart usbmuxd 2>/dev/null || echo "Warning: Could not restart usbmuxd (may need root)" >&2
fi

# ============================================================
# 7. Installation (if in install mode)
# ============================================================
if [ "$INSTALL_MODE" = "install" ]; then
    echo ""
    echo "==> Installing VectoSlate..."

    # Create installation directories
    mkdir -p "$HOME/.local/bin"
    mkdir -p "$HOME/.local/share/VectoSlate"
    mkdir -p "$HOME/.local/share/applications"

    # Stop any running VectoSlate process
    pkill -9 VectoSlate 2>/dev/null || true
    sleep 1

    # Clean up target (file or directory)
    rm -rf "$HOME/.local/bin/VectoSlate" 2>/dev/null || true

    # Copy binary
    echo "Installing binary to $HOME/.local/bin/VectoSlate..."
    cp "$BINARY" "$HOME/.local/bin/VectoSlate"
    chmod +x "$HOME/.local/bin/VectoSlate"

    # Create .desktop file (works with all desktop environments)
    echo "Creating desktop entry..."
    cat > "$HOME/.local/share/applications/vectoslate.desktop" << 'DESKTOP_ENTRY'
[Desktop Entry]
Name=VectoSlate
Comment=Vector-based handwriting/slate application
Exec=/home/kage/.local/bin/VectoSlate
Icon=application-x-executable
Terminal=false
Type=Application
Categories=Utils;Education;Science;
Keywords=vector;handwriting;tablet;draw;
StartupNotify=true
DESKTOP_ENTRY

    # Update desktop database
    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database -u "$HOME/.local/share/applications" 2>/dev/null || true
    fi

    # Ensure ~/.local/bin is in PATH (add warning if not)
    if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
        echo ""
        echo "Note: $HOME/.local/bin is not in your PATH."
        echo "Add the following to your shell config (e.g., ~/.bashrc or ~/.zshrc):"
        echo ""
        echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
        echo ""
        echo "Then run: source ~/.bashrc  (or restart your terminal)"
    fi

    echo ""
    echo "==> Installation complete!"
    echo "You can now launch VectoSlate from your application menu or run it directly with:"
    echo "  $HOME/.local/bin/VectoSlate"
    echo ""
    echo "Or use the desktop shortcut in your environment's application launcher."
else
    echo ""
    echo "Done. Build only mode. Run the server with:"
    echo "  $RELEASE_DIR/VectoSlate"
fi

VectoSlate &
