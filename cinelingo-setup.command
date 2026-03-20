#!/bin/bash
# CineLingo Setup — macOS
CONFIG_DIR="$HOME/.config/cinelingo"
CONFIG_FILE="$CONFIG_DIR/config.json"
mkdir -p "$CONFIG_DIR"

echo "╔══════════════════════════════════════╗"
echo "║     CineLingo Setup (macOS)          ║"
echo "╚══════════════════════════════════════╝"
echo ""
echo "Choose AI provider:"
echo "  1) OpenAI (Whisper + GPT)"
echo "  2) Anthropic (Claude + Whisper)"
read -p "Enter 1 or 2 [1]: " choice
choice=${choice:-1}

if [ "$choice" = "2" ]; then
  read -p "Anthropic API Key: " ANTHRO_KEY
  read -p "OpenAI API Key (for Whisper): " OPENAI_KEY
  cat > "$CONFIG_FILE" << EOF
{
  "provider": "anthropic",
  "apiKey": "$ANTHRO_KEY",
  "asrApiKey": "$OPENAI_KEY",
  "sourceLang": "en",
  "targetLang": "fa"
}
EOF
else
  read -p "OpenAI API Key: " OPENAI_KEY
  cat > "$CONFIG_FILE" << EOF
{
  "provider": "openai",
  "apiKey": "$OPENAI_KEY",
  "sourceLang": "en",
  "targetLang": "fa"
}
EOF
fi

echo ""
echo "✓ Saved to $CONFIG_FILE"
echo ""
echo "To play: ./cinelingo-start.command movie.mkv"
echo "Or click ⚙ in the player bar for GUI setup."
