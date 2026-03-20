const { ProviderInterface } = require("./ProviderInterface");
const OpenAI = require("openai");
const { Readable } = require("stream");
const { writeFileSync, unlinkSync } = require("fs");
const path = require("path");
const os = require("os");

/**
 * OpenAIProvider
 *
 * Uses:
 *  - Whisper API (whisper-1) for speech-to-text
 *  - GPT model for text translation
 */
class OpenAIProvider extends ProviderInterface {
  constructor(apiKey, options = {}) {
    super(apiKey, options);
    this.client = new OpenAI({ apiKey });
    this.translationModel = options.translationModel || "gpt-4o-mini";
  }

  get name() {
    return "openai";
  }

  /**
   * Transcribe raw PCM audio using Whisper API.
   * The Whisper API expects a file, so we write a temporary WAV.
   */
  async transcribe(audioBuffer, options = {}) {
    // Convert raw PCM buffer to a WAV file (Whisper needs a file format)
    const wavBuffer = this._pcmToWav(audioBuffer, 16000, 1);

    // Write to temp file (OpenAI SDK expects a file path or stream)
    const tmpPath = path.join(
      os.tmpdir(),
      `subtitle_chunk_${Date.now()}.wav`
    );
    writeFileSync(tmpPath, wavBuffer);

    try {
      const fs = require("fs");
      const response = await this.client.audio.transcriptions.create({
        model: "whisper-1",
        file: fs.createReadStream(tmpPath),
        response_format: "verbose_json",
        ...(options.language ? { language: options.language } : {}),
        // Feed previous transcription as prompt — this is Whisper's context mechanism.
        // It "conditions" the model on what was just said, so it can better predict
        // what comes next. This is the #1 way to improve accuracy for continuous speech.
        ...(options.previousText ? { prompt: options.previousText } : {}),
      });

      return {
        text: response.text || "",
        language: response.language || "unknown",
        segments: response.segments || [],
        // Average no_speech_prob across segments — high means Whisper thinks it's not speech
        noSpeechProb: (response.segments && response.segments.length > 0)
          ? response.segments.reduce((sum, s) => sum + (s.no_speech_prob || 0), 0) / response.segments.length
          : 0,
      };
    } finally {
      // Clean up temp file
      try {
        unlinkSync(tmpPath);
      } catch (_) {}
    }
  }

  /**
   * Translate text using a GPT model.
   */
  async translate(text, sourceLang, targetLang) {
    if (!text.trim()) return { text: "" };

    // Normalize: en-gb → en for comparison, but keep full name for prompt
    const sourceBase = sourceLang.split("-")[0];
    const targetBase = targetLang.split("-")[0];
    if (sourceBase === targetBase) return { text };

    const isBritish = sourceLang === "en-gb";
    const sourceName = isBritish ? "British English" : sourceLang;

    const response = await this.client.chat.completions.create({
      model: this.translationModel,
      temperature: 0.3,
      max_tokens: 500,
      messages: [
        {
          role: "system",
          content: `You are a subtitle translator for movies and TV shows. Translate the following ${sourceName} text to ${targetLang}. Rules:
- Output ONLY the translated text, nothing else
- FIRST fix any speech recognition errors (misheard words, broken sentences) using context, then translate
- Use casual, everyday language — NOT formal or literary style
- Keep it concise for subtitle reading
- Preserve the tone: rude stays rude, funny stays funny
${isBritish ? '- The source is British English — understand British idioms, slang, and vocabulary (e.g. "brilliant" = great, "sorted" = done, "cheers" = thanks, "nicked" = stolen, "dodgy" = suspicious)' : ''}
- For Persian/Farsi: use عامیانه not رسمی. Use "می‌خوام" not "می‌خواهم", "نمی‌تونم" not "نمی‌توانم", "می‌گم" not "می‌گویم", "چیکار" not "چه کار"
- Do not add explanations or notes`,
        },
        {
          role: "user",
          content: text,
        },
      ],
    });

    return {
      text: response.choices[0].message.content.trim(),
    };
  }

  /**
   * Convert raw PCM s16le buffer to WAV format.
   */
  _pcmToWav(pcmBuffer, sampleRate, numChannels) {
    const bytesPerSample = 2;
    const dataSize = pcmBuffer.length;
    const headerSize = 44;
    const fileSize = headerSize + dataSize;

    const wav = Buffer.alloc(fileSize);

    // RIFF header
    wav.write("RIFF", 0);
    wav.writeUInt32LE(fileSize - 8, 4);
    wav.write("WAVE", 8);

    // fmt chunk
    wav.write("fmt ", 12);
    wav.writeUInt32LE(16, 16); // chunk size
    wav.writeUInt16LE(1, 20); // PCM format
    wav.writeUInt16LE(numChannels, 22);
    wav.writeUInt32LE(sampleRate, 24);
    wav.writeUInt32LE(sampleRate * numChannels * bytesPerSample, 28); // byte rate
    wav.writeUInt16LE(numChannels * bytesPerSample, 32); // block align
    wav.writeUInt16LE(bytesPerSample * 8, 34); // bits per sample

    // data chunk
    wav.write("data", 36);
    wav.writeUInt32LE(dataSize, 40);
    pcmBuffer.copy(wav, 44);

    return wav;
  }
}

module.exports = { OpenAIProvider };
