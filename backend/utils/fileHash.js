const crypto = require("crypto");
const fs = require("fs");

/**
 * Generate a fast, unique hash for a video file.
 *
 * Strategy: hash the filename + file size + first 1MB of content.
 * This is fast (doesn't read the whole file) and reliably unique
 * for practical purposes.
 *
 * @param {string} filePath - Absolute path to the video file
 * @returns {Promise<string>} - hex hash string
 */
async function getFileHash(filePath) {
  const stats = fs.statSync(filePath);
  const hash = crypto.createHash("sha256");

  // Include filename and size in the hash
  hash.update(filePath);
  hash.update(String(stats.size));

  // Read first 1MB of the file for content fingerprint
  const SAMPLE_SIZE = 1024 * 1024; // 1MB
  const fd = fs.openSync(filePath, "r");
  const buffer = Buffer.alloc(Math.min(SAMPLE_SIZE, stats.size));
  fs.readSync(fd, buffer, 0, buffer.length, 0);
  fs.closeSync(fd);

  hash.update(buffer);

  return hash.digest("hex");
}

module.exports = { getFileHash };
