const { ProviderInterface } = require("./ProviderInterface");
const Anthropic = require("@anthropic-ai/sdk");
const { writeFileSync, unlinkSync, createReadStream } = require("fs");
const path = require("path");
const os = require("os");

/**
 * AnthropicProvider
 *
 * Uses Claude for high-quality translation.
 *
 * For ASR: Anthropic doesn't offer a speech-to-text API, so this provider
 * requires a separate ASR key. By default it uses OpenAI Whisper for ASR.
 * You can pass `asrApiKey` in options to configure this.
 *
 * Why use this? Claude produces noticeably better translations for nuanced
 * dialogue, idioms, and cultural context compared to simpler translation models.
 */
class AnthropicProvider extends ProviderInterface {
  constructor(apiKey, options = {}) {
    super(apiKey, options);

    this.client = new Anthropic({ apiKey });
    this.model = options.model || "claude-sonnet-4-20250514";

    // ASR is handled by OpenAI Whisper (since Anthropic has no ASR API)
    // User provides a separate OpenAI key for ASR, or we skip ASR
    this.asrApiKey = options.asrApiKey || null;
    this.openaiClient = null;

    if (this.asrApiKey) {
      const OpenAI = require("openai");
      this.openaiClient = new OpenAI({ apiKey: this.asrApiKey });
    }
  }

  get name() {
    return "anthropic";
  }

  /**
   * Transcribe audio. Requires asrApiKey to be set (uses Whisper).
   */
  async transcribe(audioBuffer, options = {}) {
    if (!this.openaiClient) {
      throw new Error(
        "Anthropic provider requires an OpenAI API key for speech-to-text (asrApiKey). " +
        "Set it in provider options."
      );
    }

    // Same WAV conversion as OpenAI provider
    const wavBuffer = this._pcmToWav(audioBuffer, 16000, 1);
    const tmpPath = path.join(os.tmpdir(), `subtitle_chunk_${Date.now()}.wav`);
    writeFileSync(tmpPath, wavBuffer);

    try {
      const fs = require("fs");
      const response = await this.openaiClient.audio.transcriptions.create({
        model: "whisper-1",
        file: fs.createReadStream(tmpPath),
        response_format: "verbose_json",
        ...(options.language ? { language: options.language } : {}),
        ...(options.previousText ? { prompt: options.previousText } : {}),
      });

      return {
        text: response.text || "",
        language: response.language || "unknown",
        segments: response.segments || [],
        noSpeechProb: (response.segments && response.segments.length > 0)
          ? response.segments.reduce((sum, s) => sum + (s.no_speech_prob || 0), 0) / response.segments.length
          : 0,
      };
    } finally {
      try { unlinkSync(tmpPath); } catch (_) {}
    }
  }

  /**
   * Translate text using Claude.
   * Claude excels at nuanced, context-aware translation.
   */
  async translate(text, sourceLang, targetLang) {
    if (!text.trim()) return { text: "" };
    const sourceBase = sourceLang.split("-")[0];
    const targetBase = targetLang.split("-")[0];
    if (sourceBase === targetBase) return { text };

    const isBritish = sourceLang === "en-gb";
    const sourceName = isBritish ? "British English" : sourceLang;

    const response = await this.client.messages.create({
      model: this.model,
      max_tokens: 500,
      temperature: 0.3,
      system: `You are a subtitle translator for movies and TV shows. Translate ${sourceName} dialogue to ${targetLang}.

Rules:
- Output ONLY the translated text
- FIRST fix any speech recognition errors (misheard words, broken grammar) using context, then translate
- Use casual, everyday language — NOT formal or literary style
- Keep translations concise for subtitle reading
- Preserve tone: rude stays rude, funny stays funny, emotional stays emotional
${isBritish ? '- Source is British English — understand British idioms and slang (e.g. "brilliant" = great, "sorted" = done, "cheers" = thanks, "nicked" = stolen, "dodgy" = suspicious, "bloody" = intensifier)' : '- Adapt idioms naturally — don\'t translate literally'}
- For Persian/Farsi: use عامیانه not رسمی. Use "می‌خوام" not "می‌خواهم", "نمی‌تونم" not "نمی‌توانم", "می‌گم" not "می‌گویم", "چیکار" not "چه کار"
- Never add explanations, notes, or quotation marks`,
      messages: [
        {
          role: "user",
          content: text,
        },
      ],
    });

    const translated = response.content
      .filter((block) => block.type === "text")
      .map((block) => block.text)
      .join("");

    return { text: translated.trim() };
  }

  _pcmToWav(pcmBuffer, sampleRate, numChannels) {
    const bytesPerSample = 2;
    const dataSize = pcmBuffer.length;
    const headerSize = 44;
    const fileSize = headerSize + dataSize;
    const wav = Buffer.alloc(fileSize);

    wav.write("RIFF", 0);
    wav.writeUInt32LE(fileSize - 8, 4);
    wav.write("WAVE", 8);
    wav.write("fmt ", 12);
    wav.writeUInt32LE(16, 16);
    wav.writeUInt16LE(1, 20);
    wav.writeUInt16LE(numChannels, 22);
    wav.writeUInt32LE(sampleRate, 24);
    wav.writeUInt32LE(sampleRate * numChannels * bytesPerSample, 28);
    wav.writeUInt16LE(numChannels * bytesPerSample, 32);
    wav.writeUInt16LE(bytesPerSample * 8, 34);
    wav.write("data", 36);
    wav.writeUInt32LE(dataSize, 40);
    pcmBuffer.copy(wav, 44);

    return wav;
  }
}

module.exports = { AnthropicProvider };
