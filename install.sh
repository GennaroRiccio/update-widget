#!/bin/bash
# Installation script for gennaro.updater Omarchy bar-widget
# This script copies the plugin files, validates, enables, and restarts the shell.

set -euo pipefail

WIDGET_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_DIR="$HOME/.config/omarchy/plugins/gennaro.updater"
SHELL_JSON="$HOME/.config/omarchy/shell.json"

echo "=== gennaro.updater: Installation script ==="

# 1. Create plugin directory
echo "Creating plugin directory..."
mkdir -p "$PLUGIN_DIR"

# 2. Copy plugin files
echo "Copying plugin files..."
cp -v "$WIDGET_DIR/manifest.json" "$PLUGIN_DIR/"
cp -v "$WIDGET_DIR/Updater.qml" "$PLUGIN_DIR/"
cp -v "$WIDGET_DIR/collect-updates.sh" "$PLUGIN_DIR/"
cp -v "$WIDGET_DIR/README.md" "$PLUGIN_DIR/" 2>/dev/null || echo "README.md not copied (optional)"

# 3. Validate the plugin
echo "Validating plugin..."
if omarchy plugin validate "$PLUGIN_DIR" > /dev/null 2>&1; then
    echo "✓ Plugin validated successfully"
else
    echo "✗ Plugin validation failed"
    exit 1
fi

# 4. Enable the plugin with right section placement
echo "Enabling plugin..."
if omarchy plugin enable gennaro.updater --section right > /dev/null 2>&1; then
    echo "✓ Plugin enabled and placed on right section (top-right corner)"
else
    echo "✗ Failed to enable plugin"
    exit 1
fi

# 5. Restart the shell (NOT refresh-shell, which resets config)
echo "Restarting the Omarchy shell..."
if omarchy-restart-shell > /dev/null 2>&1; then
    echo "✓ Shell restarted successfully"
    echo ""
    echo "=== Installation complete ==="
    echo ""
    echo "The widget should now appear in the top-right corner of the bar."
    echo "Left-click the icon to open the update panel."
    echo "Right-click or middle-click to refresh."
    echo "The panel shows pending Omarchy, system, and AUR updates."
    echo ""
    echo "To update: click 'Update now' which runs 'omarchy-launch-floating-terminal-with-presentation omarchy-update'."
    echo ""
    echo "If you see 'No updates', the system is currently up to date."
    echo ""
    echo "Troubleshooting:"
    echo "  - If the widget doesn't appear, run: omarchy plugin list"
    echo "  - To remove: omarchy plugin disable gennaro.updater && rm -rf $PLUGIN_DIR && omarchy-restart-shell"
    echo "  - For issues, see: $WIDGET_DIR/README.md"
else
    echo "✗ Failed to restart shell"
    exit 1
fi