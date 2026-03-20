/**
 * ProviderInterface
 *
 * Abstract interface that every AI provider must implement.
 * This is the contract between the subtitle pipeline and any
 * ASR/translation service (OpenAI, Anthropic, Deepgram, Google, etc.)
 */
class ProviderInterface {
  constructor(apiKey, options = {}) {
    if (new.target === ProviderInterface) {
      throw new Error("ProviderInterface is abstract — use a concrete provider");
    }
    this.apiKey = apiKey;
    this.options = options;
  }

  /**
   * Transcribe an audio buffer to text.
   *
   * @param {Buffer} audioBuffer - Raw PCM audio (16kHz, mono, s16le)
   * @param {Object} options
   * @param {string|null} options.language - ISO language code hint, or null for auto-detect
   * @returns {Promise<{ text: string, language: string, segments?: Array }>}
   */
  async transcribe(audioBuffer, options = {}) {
    throw new Error("transcribe() not implemented");
  }

  /**
   * Translate text from one language to another.
   *
   * @param {string} text - Source text
   * @param {string} sourceLang - ISO language code of source
   * @param {string} targetLang - ISO language code of target
   * @returns {Promise<{ text: string }>}
   */
  async translate(text, sourceLang, targetLang) {
    throw new Error("translate() not implemented");
  }

  /**
   * Get the provider's display name.
   * @returns {string}
   */
  get name() {
    throw new Error("name getter not implemented");
  }

  /**
   * List of supported target languages for translation.
   * @returns {string[]}
   */
  getSupportedLanguages() {
    return [
      "en", "es", "fr", "de", "it", "pt", "ru", "zh", "ja", "ko",
      "ar", "hi", "tr", "pl", "nl", "sv", "da", "no", "fi", "cs",
      "el", "he", "th", "vi", "id", "ms", "fa", "uk", "ro", "hu",
    ];
  }
}

module.exports = { ProviderInterface };
