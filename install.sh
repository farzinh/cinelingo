#!/bin/bash
# CineLingo Installer — sets up the MPV plugin and backend

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTALL_DIR="$HOME/.local/share/cinelingo"
BIN_DIR="$HOME/.local/bin"
MPV_SCRIPTS="$HOME/.config/mpv/scripts"

echo "╔══════════════════════════════════════╗"
echo "║     Installing CineLingo             ║"
echo "╚══════════════════════════════════════╝"
echo ""

# Check deps
MISSING=""
command -v mpv    &>/dev/null || MISSING="$MISSING mpv"
command -v node   &>/dev/null || MISSING="$MISSING nodejs"
command -v ffmpeg &>/dev/null || MISSING="$MISSING ffmpeg"
command -v curl   &>/dev/null || MISSING="$MISSING curl"

if [ -n "$MISSING" ]; then
  echo "Missing dependencies:$MISSING"
  echo "Install with: sudo apt install$MISSING"
  exit 1
fi

# Create directories
mkdir -p "$INSTALL_DIR" "$BIN_DIR" "$MPV_SCRIPTS" "$HOME/.config/cinelingo"

# Copy files
echo "→ Copying backend to $INSTALL_DIR/backend..."
cp -r "$SCRIPT_DIR/backend" "$INSTALL_DIR/"

echo "→ Installing MPV plugin..."
cp "$SCRIPT_DIR/scripts/cinelingo.lua" "$MPV_SCRIPTS/"

echo "→ Installing CLI tools..."
# cinelingo-start
cat > "$BIN_DIR/cinelingo-start" << BINEOF
#!/bin/bash
INSTALL_DIR="$INSTALL_DIR"
SCRIPTS_DIR="$MPV_SCRIPTS"

# Install deps if needed
if [ ! -d "\$INSTALL_DIR/backend/node_modules" ]; then
  cd "\$INSTALL_DIR/backend" && npm install --production
fi

# Start backend if not running
if ! curl -s --max-time 1 http://127.0.0.1:9457/status >/dev/null 2>&1; then
  cd "\$INSTALL_DIR/backend" && node server.js &
  sleep 1
fi

if [ -n "\$1" ]; then
  mpv "\$@"
else
  echo "CineLingo backend running. Play any file with: mpv <file>"
  echo "CineLingo plugin auto-loads from $MPV_SCRIPTS/cinelingo.lua"
  echo "Press Ctrl+C to stop."
  wait
fi
BINEOF
chmod +x "$BIN_DIR/cinelingo-start"

# cinelingo-setup
cp "$SCRIPT_DIR/cinelingo-setup" "$BIN_DIR/cinelingo-setup"
chmod +x "$BIN_DIR/cinelingo-setup"

# Install backend deps
echo "→ Installing Node.js dependencies..."
cd "$INSTALL_DIR/backend" && npm install --production 2>&1 | tail -1

echo ""
echo "✓ Installed successfully!"
echo ""
echo "Next steps:"
echo "  1. Run: cinelingo-setup          (configure API keys)"
echo "  2. Run: cinelingo-start movie.mkv (play with translation)"
echo ""
echo "The MPV plugin auto-loads for every mpv session."
echo "Make sure $BIN_DIR is in your PATH."
echo ""
