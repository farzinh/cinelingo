const { spawn } = require("child_process");
const { EventEmitter } = require("events");

/**
 * AudioExtractor — On-Demand Chunk Extraction
 *
 * Instead of streaming the entire file (which runs at disk speed, not playback speed),
 * this extracts specific time ranges on demand.
 *
 * Usage:
 *   const extractor = new AudioExtractor(filePath, { chunkDurationMs: 2000 });
 *   const { buffer } = await extractor.extractChunk(startTimeSec, durationSec);
 */
class AudioExtractor extends EventEmitter {
  constructor(filePath, options = {}) {
    super();
    this.filePath = filePath;
    this.sampleRate = options.sampleRate || 16000;
    this.channels = 1;
    this.chunkDurationMs = options.chunkDurationMs || 2000;
    this._activeProcess = null;
  }

  /**
   * Extract a specific audio chunk from the video file.
   *
   * @param {number} startSec - Start time in seconds
   * @param {number} durationSec - Duration in seconds
   * @returns {Promise<{ buffer: Buffer }>}
   */
  extractChunk(startSec, durationSec) {
    return new Promise((resolve, reject) => {
      const args = [
        "-ss", String(startSec),
        "-t", String(durationSec),
        "-i", this.filePath,
        "-vn",
        "-acodec", "pcm_s16le",
        "-ar", String(this.sampleRate),
        "-ac", String(this.channels),
        "-f", "s16le",
        "pipe:1",
      ];

      const proc = spawn(this._getFFmpegPath(), args, {
        stdio: ["ignore", "pipe", "pipe"],
      });

      this._activeProcess = proc;
      const chunks = [];

      proc.stdout.on("data", (data) => chunks.push(data));

      proc.stderr.on("data", () => {
        // FFmpeg writes progress to stderr — ignore
      });

      proc.on("close", (code) => {
        this._activeProcess = null;
        if (chunks.length === 0) {
          resolve({ buffer: null });
        } else {
          resolve({ buffer: Buffer.concat(chunks) });
        }
      });

      proc.on("error", (err) => {
        this._activeProcess = null;
        reject(err);
      });
    });
  }

  /**
   * Cancel any active extraction.
   */
  cancel() {
    if (this._activeProcess) {
      this._activeProcess.kill("SIGTERM");
      this._activeProcess = null;
    }
  }

  _getFFmpegPath() {
    // In production, resolve from bundled resources
    return "ffmpeg";
  }
}

module.exports = { AudioExtractor };
