const http = require("http");
const path = require("path");
const fs = require("fs");
const os = require("os");
const { AudioExtractor } = require("./pipeline/AudioExtractor");
const { SubtitleManager } = require("./pipeline/SubtitleManager");
const { createProvider } = require("./pipeline/providers");

const PORT = 9457;
const SUBS_PATH = path.join(os.tmpdir(), "cinelingo-subs.srt");
const CONFIG_DIR = process.platform === "win32"
  ? path.join(process.env.APPDATA || os.homedir(), "cinelingo")
  : path.join(os.homedir(), ".config", "cinelingo");
const CONFIG_PATH = path.join(CONFIG_DIR, "config.json");

// ─── State ────────────────────────────────────────────────────────
let provider = null;
let audioExtractor = null;
let subtitleManager = null;
let pipelineActive = false;
let pipelineFile = null;
let pipelineTargetLang = null;
let pipelineSourceLang = null;
let processedChunks = new Set();
let lastEmittedTexts = [];
let lastTranscription = "";
let cueCount = 0;
const CHUNK_SEC = 5;

// ─── Config ───────────────────────────────────────────────────────
function loadConfig() {
  try {
    const dir = path.dirname(CONFIG_PATH);
    if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
    if (fs.existsSync(CONFIG_PATH)) return JSON.parse(fs.readFileSync(CONFIG_PATH, "utf-8"));
  } catch (e) {}
  return {};
}

function saveConfig(cfg) {
  try {
    const dir = path.dirname(CONFIG_PATH);
    if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(CONFIG_PATH, JSON.stringify(cfg, null, 2), "utf-8");
  } catch (e) { console.error("Config save error:", e.message); }
}

// ─── Audio Analysis / Hallucination Filter ────────────────────────
function calculateRMS(buf) {
  if (!buf || buf.length < 2) return 0;
  let sum = 0; const n = buf.length / 2;
  for (let i = 0; i < buf.length; i += 2) { const s = buf.readInt16LE(i); sum += s * s; }
  return Math.sqrt(sum / n);
}

const HALL = [
  /thanks?\s*(for|you)/i, /thank\s*you/i, /terima\s*kasih/i,
  /gracias/i, /merci/i, /danke/i, /grazie/i, /obrigad[oa]/i,
  /شكرا/, /ありがとう/, /감사/,
  /subscribe/i, /like\s*(and|&)\s*subscribe/i, /share\s*this\s*video/i,
  /see\s*you\s*(in|next|tomorrow|later)/i, /peace\s*out/i, /i'?m\s*out\.?\s*bye/i,
  /transcribed\s*by/i, /subtitl(es?|ing)\s*by/i, /translated\s*by/i, /captions?\s*by/i,
  /sous[- ]?titr/i, /sottotitol/i, /amara\.org/i, /otter\.ai/i,
  /^\[.*\]$/, /^\(.*\)$/,
  /^(bye|goodbye|hey|hi|oh|ah|um|uh|hmm|okay|ok|yes|no|wow|well|so|the end|silence|music|applause|laughter)\.?$/i,
  /https?:\/\//i, /www\./i, /\.com|\.org|\.ai|\.net/i,
];

function isHall(text, nsp) {
  const c = text.trim(), l = c.toLowerCase();
  if (!l || nsp > 0.6 || c.length === 1) return true;
  if (l.replace(/[^a-zA-Z0-9\u0080-\uffff]/g, "").length <= 2) return true;
  if (/^[\s\p{Emoji_Presentation}\p{Extended_Pictographic}.,!?;:\-–—…'"()\[\]{}♪♫🎵🎶*#📢🙏🔥💯👏❤️]+$/u.test(c)) return true;
  for (const p of HALL) if (p.test(c)) return true;
  if (lastEmittedTexts.filter(t => t === l).length >= 2) return true;
  return false;
}

// ─── Subtitle File Writing ────────────────────────────────────────
function writeSrt(cues) {
  const sorted = [...cues].sort((a, b) => a.startMs - b.startMs);
  let srt = "";
  sorted.forEach((cue, i) => {
    const text = cue.translatedText || cue.sourceText || "";
    if (!text) return;
    srt += `${i + 1}\n${msToSrt(cue.startMs)} --> ${msToSrt(cue.endMs)}\n${text}\n\n`;
  });
  fs.writeFileSync(SUBS_PATH, srt, "utf-8");
}

function msToSrt(ms) {
  const h = Math.floor(ms / 3600000), m = Math.floor((ms % 3600000) / 60000);
  const s = Math.floor((ms % 60000) / 1000), ml = ms % 1000;
  return `${String(h).padStart(2, "0")}:${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")},${String(ml).padStart(3, "0")}`;
}

// ─── Process Chunk ────────────────────────────────────────────────
async function processChunk(chunkId, startSec, durSec, startMs, endMs) {
  try {
    const { buffer } = await audioExtractor.extractChunk(startSec, durSec);
    if (!buffer || buffer.length < 800) return;
    if (calculateRMS(buffer) < 200) return;

    const whisperLang = pipelineSourceLang ? pipelineSourceLang.split("-")[0] : null;
    const tr = await provider.transcribe(buffer, {
      language: whisperLang || null,
      previousText: lastTranscription || null,
    });
    if (!tr || !tr.text.trim()) return;

    const text = tr.text.trim(), lang = tr.language || "unknown", nsp = tr.noSpeechProb || 0;
    if (isHall(text, nsp)) { console.log(`[FILTERED] "${text}" (nsp=${(nsp * 100).toFixed(0)}%)`); return; }

    lastTranscription = text;
    lastEmittedTexts.push(text.toLowerCase().trim());
    if (lastEmittedTexts.length > 10) lastEmittedTexts.shift();

    const needsTr = pipelineTargetLang !== "auto" && lang !== "unknown" && lang !== pipelineTargetLang;
    const cue = { id: chunkId, startMs, endMs, sourceText: text, translatedText: text, status: "final", detectedLang: lang };

    if (needsTr) {
      const srcLang = pipelineSourceLang || lang;
      const t = await provider.translate(text, srcLang, pipelineTargetLang);
      cue.translatedText = t.text;
    }

    console.log(`[CUE] ${chunkId} [${lang}] "${text}" → "${cue.translatedText}"`);
    subtitleManager.addCue(cue);
    cueCount++;
    writeSrt(subtitleManager.getAllCues());
  } catch (e) { console.error(`Chunk [${chunkId}]:`, e.message); }
}

// ─── HTTP Server ──────────────────────────────────────────────────
function parseBody(req) {
  return new Promise((resolve) => {
    let body = "";
    req.on("data", c => body += c);
    req.on("end", () => {
      try { resolve(JSON.parse(body)); } catch (e) { resolve({}); }
    });
  });
}

const server = http.createServer(async (req, res) => {
  res.setHeader("Content-Type", "application/json");
  res.setHeader("Access-Control-Allow-Origin", "*");

  const url = req.url;
  const method = req.method;

  try {
    // ─── GET /status ──────────────────────────────────────
    if (url === "/status" && method === "GET") {
      const cfg = loadConfig();
      res.end(JSON.stringify({
        running: pipelineActive,
        cues: cueCount,
        file: pipelineFile ? path.basename(pipelineFile) : null,
        targetLang: pipelineTargetLang,
        sourceLang: pipelineSourceLang,
        subsPath: SUBS_PATH,
        configured: !!cfg.apiKey,
        provider: cfg.provider || "openai",
      }));
      return;
    }

    // ─── POST /configure ──────────────────────────────────
    if (url === "/configure" && method === "POST") {
      const body = await parseBody(req);
      const cfg = loadConfig();
      if (body.provider) cfg.provider = body.provider;
      if (body.apiKey) cfg.apiKey = body.apiKey;
      if (body.asrApiKey) cfg.asrApiKey = body.asrApiKey;
      if (body.sourceLang !== undefined) cfg.sourceLang = body.sourceLang;
      if (body.targetLang !== undefined) cfg.targetLang = body.targetLang;
      saveConfig(cfg);

      // Create provider
      try {
        const opts = {};
        if (cfg.provider === "anthropic") opts.asrApiKey = cfg.asrApiKey;
        provider = createProvider(cfg.provider || "openai", cfg.apiKey, opts);
        res.end(JSON.stringify({ success: true }));
      } catch (e) {
        res.end(JSON.stringify({ success: false, error: e.message }));
      }
      return;
    }

    // ─── POST /start ──────────────────────────────────────
    if (url === "/start" && method === "POST") {
      const body = await parseBody(req);
      if (!provider) {
        // Try loading from config
        const cfg = loadConfig();
        if (cfg.apiKey) {
          const opts = {};
          if (cfg.provider === "anthropic") opts.asrApiKey = cfg.asrApiKey;
          provider = createProvider(cfg.provider || "openai", cfg.apiKey, opts);
        } else {
          res.end(JSON.stringify({ success: false, error: "Not configured. Run: cinelingo-setup" }));
          return;
        }
      }

      // Stop existing
      if (audioExtractor) audioExtractor.cancel();
      pipelineActive = true;
      pipelineFile = body.file;
      pipelineTargetLang = body.targetLang || "auto";
      pipelineSourceLang = body.sourceLang || null;
      processedChunks = new Set();
      lastEmittedTexts = [];
      lastTranscription = "";
      cueCount = 0;
      subtitleManager = new SubtitleManager();
      audioExtractor = new AudioExtractor(body.file, { sampleRate: 16000 });
      fs.writeFileSync(SUBS_PATH, "", "utf-8");

      res.end(JSON.stringify({ success: true, subsPath: SUBS_PATH }));
      return;
    }

    // ─── POST /stop ───────────────────────────────────────
    if (url === "/stop" && method === "POST") {
      pipelineActive = false;
      if (audioExtractor) audioExtractor.cancel();
      res.end(JSON.stringify({ success: true, cues: cueCount }));
      return;
    }

    // ─── POST /report-time ────────────────────────────────
    if (url === "/report-time" && method === "POST") {
      const body = await parseBody(req);
      if (!pipelineActive || !audioExtractor || !provider) {
        res.end(JSON.stringify({ ok: false })); return;
      }

      const currentTime = body.time || 0;
      const idx = Math.floor(currentTime / CHUNK_SEC);
      let queued = 0;

      for (let i = idx; i <= idx + 1; i++) {
        const key = `chunk_${i}`;
        if (processedChunks.has(key)) continue;
        processedChunks.add(key);
        queued++;
        const ss = i * CHUNK_SEC, sMs = Math.round(ss * 1000), eMs = Math.round((ss + CHUNK_SEC) * 1000);
        processChunk(key, ss, CHUNK_SEC, sMs, eMs).catch(e => console.error("Chunk:", e.message));
      }

      res.end(JSON.stringify({ ok: true, cues: cueCount, queued }));
      return;
    }

    // ─── POST /clear-cache ────────────────────────────────
    if (url === "/clear-cache" && method === "POST") {
      fs.writeFileSync(SUBS_PATH, "", "utf-8");
      cueCount = 0;
      res.end(JSON.stringify({ success: true }));
      return;
    }

    // ─── GET /config ──────────────────────────────────────
    if (url === "/config" && method === "GET") {
      const cfg = loadConfig();
      // Don't expose full keys
      res.end(JSON.stringify({
        provider: cfg.provider || "openai",
        sourceLang: cfg.sourceLang || "en",
        targetLang: cfg.targetLang || "auto",
        hasApiKey: !!cfg.apiKey,
        hasAsrKey: !!cfg.asrApiKey,
      }));
      return;
    }

    res.statusCode = 404;
    res.end(JSON.stringify({ error: "Not found" }));
  } catch (e) {
    res.statusCode = 500;
    res.end(JSON.stringify({ error: e.message }));
  }
});

server.listen(PORT, "127.0.0.1", () => {
  console.log(`[CineLingo Backend] Running on http://127.0.0.1:${PORT}`);
  console.log(`[CineLingo Backend] Subtitles: ${SUBS_PATH}`);
  console.log(`[CineLingo Backend] Config: ${CONFIG_PATH}`);

  // Auto-configure from saved config
  const cfg = loadConfig();
  if (cfg.apiKey) {
    try {
      const opts = {};
      if (cfg.provider === "anthropic") opts.asrApiKey = cfg.asrApiKey;
      provider = createProvider(cfg.provider || "openai", cfg.apiKey, opts);
      console.log(`[CineLingo Backend] Provider: ${cfg.provider || "openai"} (auto-loaded)`);
    } catch (e) {
      console.error("[CineLingo Backend] Provider error:", e.message);
    }
  } else {
    console.log("[CineLingo Backend] No API key configured. Run: cinelingo-setup");
  }
});
