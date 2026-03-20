#!/bin/bash
# CineLingo macOS Installer
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTALL_DIR="$HOME/.local/share/cinelingo"
BIN_DIR="$HOME/.local/bin"
MPV_SCRIPTS="$HOME/.config/mpv/scripts"

echo "Installing CineLingo for macOS..."

MISSING=""
command -v mpv &>/dev/null || MISSING="$MISSING mpv"
command -v node &>/dev/null || MISSING="$MISSING node"
command -v ffmpeg &>/dev/null || MISSING="$MISSING ffmpeg"
if [ -n "$MISSING" ]; then
  echo "Missing:$MISSING"
  echo "Install with: brew install$MISSING"
  exit 1
fi

mkdir -p "$INSTALL_DIR" "$BIN_DIR" "$MPV_SCRIPTS"
cp -r "$SCRIPT_DIR/backend" "$INSTALL_DIR/"
cp "$SCRIPT_DIR/scripts/cinelingo.lua" "$MPV_SCRIPTS/"
cp "$SCRIPT_DIR/cinelingo-start" "$BIN_DIR/"
cp "$SCRIPT_DIR/cinelingo-setup" "$BIN_DIR/"
chmod +x "$BIN_DIR/cinelingo-start" "$BIN_DIR/cinelingo-setup"
cd "$INSTALL_DIR/backend" && npm install --production 2>&1 | tail -1

echo ""
echo "✓ Installed! CineLingo auto-loads with every mpv session."
echo "  Run: cinelingo-setup (configure API)"
echo "  Then: mpv movie.mkv"
echo ""
echo "Make sure $BIN_DIR is in your PATH:"
echo "  echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc"
