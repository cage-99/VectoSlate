#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTALL_DIR="$HOME/.local/share/vectoslate"
BIN_DIR="$INSTALL_DIR/bin"
DESKTOP_DIR="$HOME/.local/share/applications"

echo "==> Installing VectoSlate..."

# Create installation directories
mkdir -p "$BIN_DIR"
mkdir -p "$DESKTOP_DIR"

# Build the server
echo "==> Building..."
cd "$SCRIPT_DIR"
./build-linux.sh

# Copy binary to install location
if [ -f "$SCRIPT_DIR/Release-linux-x86_64/VectoSlate" ]; then
    cp "$SCRIPT_DIR/Release-linux-x86_64/VectoSlate" "$BIN_DIR/VectoSlate"
else
    echo "Error: Binary not found after build!" >&2
    exit 1
fi

# Create .desktop file
cat > "$DESKTOP_DIR/vectoslate.desktop" << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=VectoSlate
Comment=Digital canvas for drawing and screen mirroring
Exec=$HOME/.local/share/vectoslate/bin/VectoSlate
Icon=application-x-executable
Terminal=false
Categories=Graphics;2DGraphics;VectorGraphics;
Keywords=drawing;illustration;vector;tablet;digital;art;
StartupNotify=true
EOF

# Update desktop database
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$DESKTOP_DIR" 2>/dev/null || true
fi

# Create desktop shortcut in ~/Desktop if it exists
if [ -d "$HOME/Desktop" ]; then
    ln -sf "$DESKTOP_DIR/vectoslate.desktop" "$HOME/Desktop/vectoslate.desktop"

    # Make desktop file executable (needed for some desktop environments)
    chmod +x "$DESKTOP_DIR/vectoslate.desktop"
fi

echo ""
echo "Installation complete!"
echo "  Binary: $BIN_DIR/VectoSlate"
echo "  Desktop entry: $DESKTOP_DIR/vectoslate.desktop"
echo ""
echo "You can now launch VectoSlate from your application menu."
echo "Or run it directly: $BIN_DIR/VectoSlate"