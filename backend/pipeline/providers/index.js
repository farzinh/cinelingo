const { OpenAIProvider } = require("./OpenAIProvider");
const { AnthropicProvider } = require("./AnthropicProvider");

/**
 * Available providers.
 * To add a new provider:
 *   1. Create a class extending ProviderInterface
 *   2. Add it to this registry
 */
const PROVIDERS = {
  openai: {
    class: OpenAIProvider,
    label: "OpenAI (Whisper + GPT)",
    description: "Uses Whisper for speech-to-text and GPT for translation",
    requiresFields: ["apiKey"],
    optionalFields: ["translationModel"],
  },
  anthropic: {
    class: AnthropicProvider,
    label: "Anthropic (Claude)",
    description:
      "Uses Claude for high-quality translation. Requires a separate OpenAI key for speech-to-text.",
    requiresFields: ["apiKey", "asrApiKey"],
    optionalFields: ["model"],
  },
  // ─── Add more providers here ─────────────────────────
  // deepgram: { ... },
  // google: { ... },
  // azure: { ... },
};

/**
 * Create a provider instance.
 *
 * @param {string} providerName - Key from PROVIDERS registry
 * @param {string} apiKey - Primary API key
 * @param {Object} options - Additional options (asrApiKey, model, etc.)
 * @returns {ProviderInterface}
 */
function createProvider(providerName, apiKey, options = {}) {
  const entry = PROVIDERS[providerName];
  if (!entry) {
    throw new Error(
      `Unknown provider: "${providerName}". Available: ${Object.keys(PROVIDERS).join(", ")}`
    );
  }
  return new entry.class(apiKey, options);
}

/**
 * Get metadata for all available providers (for the settings UI).
 */
function getAvailableProviders() {
  return Object.entries(PROVIDERS).map(([key, val]) => ({
    id: key,
    label: val.label,
    description: val.description,
    requiresFields: val.requiresFields,
    optionalFields: val.optionalFields,
  }));
}

module.exports = { createProvider, getAvailableProviders, PROVIDERS };
