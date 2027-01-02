#!/bin/bash
set -euo pipefail

# install-virtual-mon.sh
# Creates a virtual headless monitor for Hyprland that hosts workspaces 11-20
# and configures InkWand to stream from it.

echo "=== InkWand Virtual Monitor Setup ==="
echo ""

# Check if running on Hyprland
if ! command -v hyprctl &> /dev/null; then
    echo "Error: hyprctl not found. This script requires Hyprland."
    exit 1
fi

# Check if we're in an Omarchy environment
OMARCHY_MONITORS_LUA="$HOME/.config/hypr/monitors.lua"
OMARCHY_STATE_DIR="$HOME/.local/state/omarchy/monitors"

echo "1. Creating headless virtual output..."
# Check if HEADLESS-1 already exists
if hyprctl monitors -j | jq -e '.[] | select(.name == "HEADLESS-1")' > /dev/null; then
    echo "   HEADLESS-1 already exists, skipping creation"
else
    hyprctl output create headless
fi

echo "2. Configuring monitor positions in $OMARCHY_MONITORS_LUA..."

# Backup existing monitors.lua
cp "$OMARCHY_MONITORS_LUA" "$OMARCHY_MONITORS_LUA.bak.$(date +%s)"

# Read current config and check if already configured
if grep -q "HEADLESS-1" "$OMARCHY_MONITORS_LUA"; then
    echo "   HEADLESS-1 already configured in monitors.lua"
else
    # Disable monitor panel settings and add both monitors with fixed positions
    cat > "$OMARCHY_MONITORS_LUA" << 'EOF'
-- Scale, resolution and arrangement are set from the monitor panel in the top
-- bar, as are refresh rate and rotation, and saved for each monitor in
-- ~/.local/state/omarchy/monitors/settings. This file is for what the panel
-- doesn't cover, and it loads after Omarchy's defaults. A choice made in the
-- panel still wins for that monitor, unless the panel's choices are switched
-- off below.
--
-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- List current monitors and supported resolutions with: hyprctl monitors all

-- Ignore the monitor panel's saved choices, so this file alone sets every
-- monitor, such as to keep the same setup in your dotfiles across machines.
-- The panel's changes then last only until Hyprland reloads. With the panel
-- off, match a monitor by its description rather than the port it's in:
-- hl.monitor({ output = "desc:Dell Inc. DELL U2723QE", mode = "preferred", position = "auto", scale = 1.5 })
omarchy_monitor_panel_settings = false

-- Scale every monitor without a choice of its own (Omarchy picks "auto").
-- hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.6 })

-- GTK and XWayland scale, a whole number (Omarchy sets 2 until a scale is
-- chosen in the panel, then follows the lowest monitor scale).
-- hl.env("GDK_SCALE", "1")

-- Keep a monitor off, such as the phantom output an Apple 6K XDR can show.
-- hl.monitor({ output = "DP-3", disabled = true })

-- Run a mode the panel doesn't offer: a resolution below 1080p or of another
-- shape, a fast rate at a resolution other than the current one, or a scale
-- outside its presets.
-- hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "auto", scale = 1.5 })

-- 10-bit color.
-- hl.monitor({ output = "DP-2", mode = "preferred", position = "auto", scale = 1, bitdepth = 10 })

-- Variable refresh rate (0 = off, 1 = always, 2 = fullscreen only).
-- hl.config({ misc = { vrr = 0 } })

-- Kept from your earlier monitors.lua, which is saved as monitors.lua.bak.1795801900.
local omarchy_gdk_scale = 1

hl.env("GDK_SCALE", tostring(omarchy_gdk_scale))

-- Real monitor (HDMI-A-1) at position 0x0
hl.monitor({
    output = "HDMI-A-1",
    mode = "preferred",
    position = "0x0",
    scale = 1
})

-- Virtual headless monitor for iPad streaming (workspaces 11-20) at position 1920x0
hl.monitor({
    output = "HEADLESS-1",
    mode = "1920x1080@60",
    position = "1920x0",
    scale = 1
})

-- Bind InkWand virtual input devices to HEADLESS-1 monitor only
hl.config({
    device = {
        { name = "inkwand-virtual-pen", output = "HEADLESS-1" },
        { name = "inkwand touch surface", output = "HEADLESS-1" }
    }
})
EOF
    echo "   Updated monitors.lua with fixed positions and device bindings"
fi

echo "3. Assigning workspace block 1 (workspaces 11-20) to HEADLESS-1..."

# Create state directory if needed
mkdir -p "$OMARCHY_STATE_DIR"

# Update workspace assignments
WORKSPACES_FILE="$OMARCHY_STATE_DIR/workspaces"
if [ -f "$WORKSPACES_FILE" ]; then
    # Check if already assigned
    if grep -q "HEADLESS-1" "$WORKSPACES_FILE"; then
        echo "   Workspace assignment already exists"
    else
        # Update the file: block 0 for real monitor, block 1 for HEADLESS-1
        # Get the real monitor identity
        REAL_IDENTITY=$(grep -v "FALLBACK\|HEADLESS" "$WORKSPACES_FILE" | head -1 | cut -f3)
        cat > "$WORKSPACES_FILE" << EOF
0	HDMI-A-1	$REAL_IDENTITY
1	HEADLESS-1	HEADLESS-1
EOF
        echo "   Updated workspace assignments"
    fi
else
    echo "   Warning: workspace state file not found, will be created on reload"
fi

# Remove merged workspaces file to force clean reconciliation
rm -f "$OMARCHY_STATE_DIR/workspaces-merged"

echo "4. Reloading Hyprland configuration..."
hyprctl reload

echo "5. Verifying setup..."
sleep 1
hyprctl monitors | grep -E "(Monitor|active workspace)"

echo ""
echo "=== Setup Complete ==="
echo ""
echo "The virtual monitor HEADLESS-1 is now configured:"
echo "  - Position: 1920x0 (right of your main monitor)"
echo "  - Resolution: 1920x1080@60Hz"
echo "  - Workspaces: 11-20 (block 1)"
echo ""
echo "To use with InkWand:"
echo "  1. Start InkWand Server"
echo "  2. Connect iPad app and select 'Graphics screen' mode"
echo "  3. The server will automatically stream from HEADLESS-1"
echo ""
echo "To switch workspaces on the virtual monitor:"
echo "  hyprctl dispatch 'o.workspaces.focus(1)'  # workspace 11"
echo "  hyprctl dispatch 'o.workspaces.focus(2)'  # workspace 12"
echo "  ... up to 10 for workspace 20"
echo ""
echo "To capture a test screenshot:"
echo "  grim -o HEADLESS-1 /tmp/headless-test.png"
echo ""
echo "To remove the virtual monitor:"
echo "  hyprctl output remove HEADLESS-1"
echo "  # Then restore your original monitors.lua from backup"