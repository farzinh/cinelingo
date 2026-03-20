#!/bin/bash
# CineLingo — macOS launcher
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKEND_DIR="$SCRIPT_DIR/backend"
SCRIPTS_DIR="$SCRIPT_DIR/scripts"

# Check deps
for cmd in mpv node curl ffmpeg; do
  if ! command -v $cmd &>/dev/null; then
    echo "Missing: $cmd"
    echo "Install with: brew install $cmd"
    exit 1
  fi
done

# Install deps if needed
[ ! -d "$BACKEND_DIR/node_modules" ] && (cd "$BACKEND_DIR" && npm install --production 2>&1 | tail -3)

# Start backend if not running
if ! curl -s --max-time 1 http://127.0.0.1:9457/status >/dev/null 2>&1; then
  cd "$BACKEND_DIR" && node server.js &
  sleep 1.5
fi

if [ -n "$1" ]; then
  exec mpv --no-osc --script="$SCRIPTS_DIR/cinelingo.lua" "$@"
else
  echo ""
  echo "Usage: ./cinelingo-start.command /path/to/movie.mkv"
  echo "  or:  mpv --no-osc --script=$SCRIPTS_DIR/cinelingo.lua <video>"
  echo ""
  echo "Backend running. Press Ctrl+C to stop."
  wait
fi
