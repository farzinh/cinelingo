/**
 * SubtitleManager
 *
 * Manages subtitle cues in memory during playback.
 * Handles cue storage, lookup by time, merging, and retrieval.
 */
class SubtitleManager {
  constructor() {
    // Map of cue ID → cue object
    this.cues = new Map();
    // Sorted array of cues by startMs for binary search
    this._sorted = [];
    this._dirty = false;
  }

  /**
   * Add or update a subtitle cue.
   * If a cue with the same ID exists and is "partial", it gets replaced.
   */
  addCue(cue) {
    this.cues.set(cue.id, { ...cue });
    this._dirty = true;
  }

  /**
   * Get the subtitle cue that should be displayed at a given time.
   */
  getCueAt(timeMs) {
    this._ensureSorted();

    // Binary search for the cue whose time range contains timeMs
    let lo = 0;
    let hi = this._sorted.length - 1;
    let result = null;

    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      const cue = this._sorted[mid];

      if (timeMs >= cue.startMs && timeMs <= cue.endMs) {
        return cue;
      } else if (timeMs < cue.startMs) {
        hi = mid - 1;
      } else {
        // timeMs > cue.endMs — this could still be the best match
        result = cue;
        lo = mid + 1;
      }
    }
    return result;
  }

  /**
   * Get all cues that overlap with a time range.
   * Useful for rendering multiple lines.
   */
  getCuesInRange(startMs, endMs) {
    this._ensureSorted();
    return this._sorted.filter(
      (cue) => cue.startMs < endMs && cue.endMs > startMs
    );
  }

  /**
   * Get the cue to display at a given video time,
   * accounting for a user-defined offset (subtitle delay).
   */
  getCueAtWithOffset(videoTimeMs, offsetMs) {
    return this.getCueAt(videoTimeMs - offsetMs);
  }

  /**
   * Return all cues sorted by start time.
   */
  getAllCues() {
    this._ensureSorted();
    return [...this._sorted];
  }

  /**
   * Get only finalized cues (for export).
   */
  getFinalCues() {
    this._ensureSorted();
    return this._sorted.filter((cue) => cue.status === "final");
  }

  /**
   * Clear all cues.
   */
  clear() {
    this.cues.clear();
    this._sorted = [];
    this._dirty = false;
  }

  /**
   * Number of stored cues.
   */
  get size() {
    return this.cues.size;
  }

  /**
   * Maintain sorted order lazily.
   */
  _ensureSorted() {
    if (this._dirty) {
      this._sorted = Array.from(this.cues.values()).sort(
        (a, b) => a.startMs - b.startMs
      );
      this._dirty = false;
    }
  }
}

module.exports = { SubtitleManager };
