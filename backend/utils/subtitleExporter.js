/**
 * Subtitle Exporter
 *
 * Converts internal subtitle cues to standard subtitle file formats.
 */

/**
 * Format milliseconds to SRT timestamp: HH:MM:SS,mmm
 */
function msToSRT(ms) {
  const hours = Math.floor(ms / 3600000);
  const minutes = Math.floor((ms % 3600000) / 60000);
  const seconds = Math.floor((ms % 60000) / 1000);
  const millis = ms % 1000;

  return (
    String(hours).padStart(2, "0") +
    ":" +
    String(minutes).padStart(2, "0") +
    ":" +
    String(seconds).padStart(2, "0") +
    "," +
    String(millis).padStart(3, "0")
  );
}

/**
 * Format milliseconds to VTT timestamp: HH:MM:SS.mmm
 */
function msToVTT(ms) {
  return msToSRT(ms).replace(",", ".");
}

/**
 * Export cues to SRT format.
 *
 * @param {Array} cues - Array of subtitle cue objects
 * @param {Object} options
 * @param {boolean} options.bilingual - Include both source and translated text
 * @returns {string} - SRT file content
 */
function exportSRT(cues, options = {}) {
  const finalCues = cues
    .filter((c) => c.status === "final" && c.translatedText)
    .sort((a, b) => a.startMs - b.startMs);

  const lines = finalCues.map((cue, index) => {
    const num = index + 1;
    const start = msToSRT(cue.startMs);
    const end = msToSRT(cue.endMs);

    let text = cue.translatedText;
    if (options.bilingual && cue.sourceText) {
      text = `${cue.sourceText}\n${cue.translatedText}`;
    }

    return `${num}\n${start} --> ${end}\n${text}`;
  });

  return lines.join("\n\n") + "\n";
}

/**
 * Export cues to WebVTT format.
 *
 * @param {Array} cues - Array of subtitle cue objects
 * @param {Object} options
 * @param {boolean} options.bilingual - Include both source and translated text
 * @returns {string} - VTT file content
 */
function exportVTT(cues, options = {}) {
  const finalCues = cues
    .filter((c) => c.status === "final" && c.translatedText)
    .sort((a, b) => a.startMs - b.startMs);

  const lines = finalCues.map((cue, index) => {
    const start = msToVTT(cue.startMs);
    const end = msToVTT(cue.endMs);

    let text = cue.translatedText;
    if (options.bilingual && cue.sourceText) {
      text = `${cue.sourceText}\n${cue.translatedText}`;
    }

    return `${start} --> ${end}\n${text}`;
  });

  return "WEBVTT\n\n" + lines.join("\n\n") + "\n";
}

module.exports = { exportSRT, exportVTT };
