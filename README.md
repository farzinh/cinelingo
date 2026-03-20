# 🎬 CineLingo — AI-Powered Live Subtitle Translation

CineLingo is an MPV plugin that transcribes and translates movie dialogue in real-time. It extracts audio from any video, sends it to OpenAI Whisper for speech recognition, then translates via GPT or Claude. Subtitles appear directly on the video — works in fullscreen, any window size, any video format.

**No Electron. No separate windows. Pure MPV plugin + lightweight Node.js backend.**

---

## How It Works

```
┌────────────────── MPV Player ──────────────────────┐
│                                                      │
│   VIDEO (any format: mkv, mp4, avi...)              │
│                                                      │
│   آقای پیکلز، بیا اینجا!                              │ ← Live translated subtitles
│                                                      │
│ ━━━━━━━━━━━━━━━━━ seekbar ━━━━━━━━━━━━━━━━━━━━━━━ │ ← Custom OSC
│ ▶ ⏪ ⏩ 00:23:52  Title           -01:10:53 🔈 🗨 🔊⛶│   (replaces MPV default)
│ ● CC │ FROM EN British → │ TO Persian ▾ │ 15 cues 💾⚙│
└──────────────────────────────────────────────────────┘
         ↕ HTTP (localhost:9457)
┌────────────────── Node.js Backend ─────────────────┐
│  FFmpeg → Whisper API → GPT/Claude → .srt file      │
│  Config: ~/.config/cinelingo/config.json             │
└────────────────────────────────────────────────────-┘
```

Every 5 seconds of audio is extracted, transcribed, translated, and displayed — all while you watch.

---

## Features

- **Real-time translation** — subtitles appear as you watch, 5-second chunks
- **16 languages** — English, Spanish, French, German, Persian, Arabic, Chinese, Japanese, Korean, and more
- **British English support** — detects British idioms and slang for better translation
- **Click-to-configure** — all controls in the video player bar, no terminal needed
- **Hallucination filter** — 3-layer filter removes Whisper's false outputs
- **Context-aware** — previous transcription fed to Whisper for better accuracy
- **Export subtitles** — save as .srt file with one click
- **Works in fullscreen** — controls scale up automatically
- **Cross-platform** — Linux, macOS, Windows

---

## Requirements

| Software | Version | Purpose |
|----------|---------|---------|
| [MPV](https://mpv.io) | 0.35+ | Video player |
| [Node.js](https://nodejs.org) | 18+ | Backend server |
| [FFmpeg](https://ffmpeg.org) | 5+ | Audio extraction |
| curl | any | HTTP communication (built into most systems) |
| **API Key** | — | OpenAI (for Whisper + GPT) or Anthropic (for Claude) + OpenAI (for Whisper) |

Optional:
- **zenity** (Linux) — for GUI dialogs. Install: `sudo apt install zenity`
- API dialogs also work natively on macOS and Windows without zenity.

---

## Installation

### 🐧 Linux (Ubuntu/Debian/Fedora/Arch)

**Install dependencies:**

```bash
# Ubuntu/Debian
sudo apt install mpv ffmpeg curl zenity
# Node.js: https://nodejs.org or:
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install nodejs

# Fedora
sudo dnf install mpv ffmpeg curl zenity nodejs

# Arch
sudo pacman -S mpv ffmpeg curl zenity nodejs npm
```

**Install CineLingo:**

```bash
# Download and extract
tar -xzf cinelingo-appC-v6.tar.gz
cd cinelingo-c

# Option A: Quick start (no global install)
cd backend && npm install && cd ..
./cinelingo-setup          # Configure API key
./cinelingo-start movie.mkv  # Play with translation

# Option B: Install globally (auto-loads with every mpv session)
./install.sh
cinelingo-setup            # Configure API key (one time)
mpv movie.mkv              # CineLingo loads automatically!
```

After `install.sh`, CineLingo is copied to:
- `~/.config/mpv/scripts/cinelingo.lua` — auto-loads with MPV
- `~/.local/share/cinelingo/backend/` — Node.js backend
- `~/.local/bin/cinelingo-start` and `cinelingo-setup` — CLI tools

---

### 🍎 macOS

**Install dependencies:**

```bash
# Install Homebrew if you don't have it
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# Install everything
brew install mpv ffmpeg node
```

**Install CineLingo:**

```bash
tar -xzf cinelingo-appC-v6.tar.gz
cd cinelingo-c

# Option A: Quick start
cd backend && npm install && cd ..
./cinelingo-setup.command          # Configure API key (or use ⚙ in player)
./cinelingo-start.command movie.mkv

# Option B: Install globally
./install-macos.sh
# Add to PATH if needed:
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc

cinelingo-setup
mpv movie.mkv    # CineLingo auto-loads!
```

**Note:** macOS uses native `osascript` dialogs for API key setup — no zenity needed. When you click ⚙ in the player, a native macOS dialog appears.

---

### 🪟 Windows

**Install dependencies:**

Using [Scoop](https://scoop.sh) (recommended):
```powershell
scoop install mpv ffmpeg nodejs
```

Or using [Chocolatey](https://chocolatey.org):
```powershell
choco install mpv ffmpeg nodejs
```

Or download manually:
- MPV: https://mpv.io/installation/ (extract, add to PATH)
- Node.js: https://nodejs.org (use installer)
- FFmpeg: https://ffmpeg.org/download.html (extract, add to PATH)

**Install CineLingo:**

```powershell
# Extract the archive (use 7-Zip or built-in)
# Open PowerShell in the cinelingo-c folder

# Option A: Quick start
cd backend
npm install
cd ..
.\cinelingo-setup.bat               # Configure API key
.\cinelingo-start.bat "C:\path\to\movie.mkv"

# Option B: Install globally (PowerShell as Administrator)
powershell -ExecutionPolicy Bypass -File install-windows.ps1

# Then just:
mpv movie.mkv    # CineLingo auto-loads!
```

After `install-windows.ps1`, files are copied to:
- `%APPDATA%\mpv\scripts\cinelingo.lua` — auto-loads with MPV
- `%APPDATA%\cinelingo\backend\` — Node.js backend
- `%APPDATA%\cinelingo\config.json` — your settings

**Windows uses native PowerShell dialogs** for API key setup — no extra software needed.

---

## Configuration

### GUI Setup (Recommended)

1. Open any video with CineLingo
2. Move your mouse to show the control bar
3. Click **⚙** (gear icon, bottom right)
4. A native dialog appears — choose provider and enter API key
5. Done! Click **CC** to start translating

### Terminal Setup (Alternative)

**Linux/macOS:**
```bash
cinelingo-setup
# or: ./cinelingo-setup
```

**Windows:**
```
cinelingo-setup.bat
```

### Manual Config File

Config is stored at:
- **Linux:** `~/.config/cinelingo/config.json`
- **macOS:** `~/.config/cinelingo/config.json`
- **Windows:** `%APPDATA%\cinelingo\config.json`

```json
{
  "provider": "openai",
  "apiKey": "sk-your-openai-key",
  "sourceLang": "en",
  "targetLang": "fa"
}
```

For Anthropic (Claude):
```json
{
  "provider": "anthropic",
  "apiKey": "sk-ant-your-anthropic-key",
  "asrApiKey": "sk-your-openai-key-for-whisper",
  "sourceLang": "en-gb",
  "targetLang": "fa"
}
```

**Note:** Even with Anthropic, you need an OpenAI key for Whisper (speech recognition). Claude doesn't have a speech API — Whisper handles all transcription.

---

## Usage

### Player Controls (Clickable)

The bottom bar replaces MPV's default controller and adds translation features:

**Row 1 — Playback (same as default MPV):**

| Control | Action |
|---------|--------|
| ▶ / ⏸ | Play / Pause |
| ⏪ | Skip back 10 seconds |
| ⏩ | Skip forward 10 seconds |
| Seekbar | Click anywhere to seek |
| 🔈 1/3 | Click to cycle audio tracks |
| 🗨 1/2 | Click to cycle subtitle tracks |
| 🔊 | Toggle mute |
| ⛶ | Toggle fullscreen |

**Row 2 — CineLingo:**

| Control | Action |
|---------|--------|
| **CC** | Toggle live translation (green = active) |
| **FROM ▾** | Choose source language (what the audio is in) |
| **TO ▾** | Choose target language (what you want subtitles in) |
| **💾** | Export subtitles as .srt file |
| **⚙** | Configure API key (red if not set) |

**Other interactions:**
- Click on video area → pause/play
- Double-click → fullscreen
- Move mouse → show controls (auto-hides after 3.5s)

### Keyboard Shortcuts

All standard MPV shortcuts still work:

| Key | Action |
|-----|--------|
| Space | Pause / Play |
| ← → | Seek ±5 seconds |
| ↑ ↓ | Volume up/down |
| F | Toggle fullscreen |
| M | Toggle mute |
| Q | Quit |

You can add custom shortcuts in `~/.config/mpv/input.conf`:
```
# Seek 15 seconds with up/down
UP    seek  15
DOWN  seek -15

# Big jumps with Shift
Shift+RIGHT seek  60
Shift+LEFT  seek -60
```

---

## Supported Languages

**Source (audio):** Auto-detect, English, English (British), Spanish, French, German, Russian, Japanese, Korean, Chinese, Arabic, Persian

**Target (subtitles):** Auto-detect, English, Spanish, French, German, Italian, Portuguese, Russian, Chinese, Japanese, Korean, Arabic, Hindi, Turkish, Persian, Dutch, Polish, Swedish, Ukrainian, Thai, Vietnamese

---

## How It Works (Technical)

1. **You click CC** → Lua plugin sends file path to the Node.js backend
2. **Every 1.5 seconds**, the plugin reports the current playback time
3. **Backend extracts 5-second audio chunks** using FFmpeg (16kHz, mono, PCM)
4. **Whisper API transcribes** the audio to text (with previous chunk as context)
5. **3-layer hallucination filter** removes false detections (confidence check, pattern matching, repeat detection)
6. **GPT/Claude translates** the text to the target language (colloquial style)
7. **Result written to a .srt file** in the temp directory
8. **Lua plugin tells MPV to reload subtitles** → text appears on screen

Each chunk is processed only once. If you seek forward/backward, only new chunks are processed.

---

## Troubleshooting

### "Backend not found"
The Lua plugin can't find `server.js`. Make sure the `backend/` folder is next to the `scripts/` folder, or run `install.sh`.

### "No API key"
Click ⚙ in the player bar, or run `cinelingo-setup`. You need an OpenAI API key at minimum.

### Subtitles not appearing
- Check the terminal for `[CUE]` log lines (they show each translated subtitle)
- Make sure the backend is running: `curl http://127.0.0.1:9457/status`
- Check if FFmpeg can read the file: `ffmpeg -i movie.mkv -f null -`

### Icons too small in fullscreen
The UI scales automatically for windows taller than 800px. If icons are still small, your OSD resolution might be limited. Try: `mpv --osd-scale=1.5 movie.mkv`

### Want the default MPV OSC back?
```bash
# Temporary (one session):
mpv --osc movie.mkv

# Permanent (remove CineLingo from auto-load):
rm ~/.config/mpv/scripts/cinelingo.lua     # Linux/macOS
del %APPDATA%\mpv\scripts\cinelingo.lua    # Windows
```

### Backend won't stop after closing MPV
```bash
# Linux/macOS:
pkill -f "node.*server.js"

# Windows (PowerShell):
Get-Process -Name node | Where-Object {$_.CommandLine -like "*server.js*"} | Stop-Process
```

---

## Uninstall

**Linux:**
```bash
rm ~/.config/mpv/scripts/cinelingo.lua
rm -rf ~/.local/share/cinelingo
rm ~/.local/bin/cinelingo-start ~/.local/bin/cinelingo-setup
rm -rf ~/.config/cinelingo  # removes saved API key
```

**macOS:**
```bash
rm ~/.config/mpv/scripts/cinelingo.lua
rm -rf ~/.local/share/cinelingo
rm ~/.local/bin/cinelingo-start ~/.local/bin/cinelingo-setup
rm -rf ~/.config/cinelingo
```

**Windows (PowerShell):**
```powershell
Remove-Item "$env:APPDATA\mpv\scripts\cinelingo.lua" -Force
Remove-Item "$env:APPDATA\cinelingo" -Recurse -Force
```

---

## Project Structure

```
cinelingo-c/
├── scripts/
│   └── cinelingo.lua              # MPV plugin (custom OSC + translation controls)
├── backend/
│   ├── server.js                  # HTTP API server (port 9457)
│   ├── package.json               # Node.js dependencies
│   ├── pipeline/
│   │   ├── AudioExtractor.js      # FFmpeg audio extraction
│   │   ├── SubtitleManager.js     # Subtitle cue tracking
│   │   └── providers/
│   │       ├── index.js           # Provider factory
│   │       ├── OpenAIProvider.js   # Whisper + GPT-4o-mini
│   │       └── AnthropicProvider.js # Whisper + Claude
│   └── utils/
│       ├── fileHash.js            # File hashing for cache
│       └── subtitleExporter.js    # SRT/VTT export
├── cinelingo-start                # Linux launcher
├── cinelingo-setup                # Linux API setup (terminal)
├── install.sh                     # Linux global installer
├── cinelingo-start.command        # macOS launcher
├── cinelingo-setup.command        # macOS API setup (terminal)
├── install-macos.sh               # macOS global installer
├── cinelingo-start.bat            # Windows launcher
├── cinelingo-setup.bat            # Windows API setup (terminal)
├── install-windows.ps1            # Windows global installer (PowerShell)
└── README.md                      # This file
```

---

## License

MIT

---

## Credits

- [MPV](https://mpv.io) — the best media player
- [OpenAI Whisper](https://platform.openai.com/docs/guides/speech-to-text) — speech recognition
- [OpenAI GPT](https://platform.openai.com/docs/guides/text-generation) / [Anthropic Claude](https://docs.anthropic.com) — translation
- [FFmpeg](https://ffmpeg.org) — audio extraction
