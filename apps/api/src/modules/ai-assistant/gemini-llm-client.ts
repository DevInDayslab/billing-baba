import type { LlmClient, LlmContent, LlmUsage, ToolDeclaration } from './types';

const BASE = 'https://generativelanguage.googleapis.com/v1beta/models';

export type GeminiLlmOptions = {
  apiKey: string;
  model?: string;
  /** 0 disables "thinking": about 2x faster for tool calling (see scripts/ai-eval). */
  thinkingBudget?: number;
  temperature?: number;
  fetchImpl?: typeof fetch;
  /** Used from the third attempt on when the main model is overloaded (429/500/503). */
  fallbackModel?: string | null;
  /** Per request (audio and PDFs take longer than text). Default 60 s. */
  timeoutMs?: number;
  /** Retry delays for 429/500/503. */
  retryDelaysMs?: number[];
};

export class GeminiLlmError extends Error {
  constructor(
    message: string,
    readonly status?: number,
  ) {
    super(message);
    this.name = 'GeminiLlmError';
  }
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

export class GeminiLlmClient implements LlmClient {
  private readonly model: string;
  private readonly thinkingBudget: number;
  private readonly temperature: number;
  private readonly fetchImpl: typeof fetch;
  private readonly retryDelays: number[];
  private readonly fallbackModel: string | null;

  constructor(private readonly options: GeminiLlmOptions) {
    this.model = options.model ?? 'gemini-flash-latest';
    this.thinkingBudget = options.thinkingBudget ?? 0;
    this.temperature = options.temperature ?? 0.2;
    this.fetchImpl = options.fetchImpl ?? fetch;
    this.retryDelays = options.retryDelaysMs ?? [500, 1500, 3000];
    this.fallbackModel =
      options.fallbackModel === undefined
        ? 'gemini-flash-lite-latest'
        : options.fallbackModel;
  }

  async generate(input: {
    system: string;
    contents: LlmContent[];
    tools: ToolDeclaration[];
    json?: boolean;
  }): Promise<{ content: LlmContent; usage: LlmUsage }> {
    const body = {
      systemInstruction: { parts: [{ text: input.system }] },
      contents: input.contents,
      ...(input.tools.length
        ? { tools: [{ functionDeclarations: input.tools }] }
        : {}),
      generationConfig: {
        temperature: this.temperature,
        ...(input.json ? { responseMimeType: 'application/json' } : {}),
        thinkingConfig: { thinkingBudget: this.thinkingBudget },
      },
    };
    // The lite models always think and reject a zero budget.
    const liteBody = {
      ...body,
      generationConfig: {
        temperature: this.temperature,
        ...(input.json ? { responseMimeType: 'application/json' } : {}),
      },
    };

    let lastError: GeminiLlmError | null = null;
    for (let attempt = 0; attempt <= this.retryDelays.length; attempt++) {
      let response: Response;
      try {
        const model =
          attempt >= 2 && this.fallbackModel ? this.fallbackModel : this.model;
        response = await this.fetchImpl(`${BASE}/${model}:generateContent`, {
          method: 'POST',
          headers: {
            'content-type': 'application/json',
            'x-goog-api-key': this.options.apiKey,
          },
          body: JSON.stringify(model.includes('lite') ? liteBody : body),
          signal: AbortSignal.timeout(this.options.timeoutMs ?? 60_000),
        });
      } catch (error) {
        lastError = new GeminiLlmError(
          `network error: ${error instanceof Error ? error.message : 'unknown'}`,
        );
        const delay = this.retryDelays[attempt];
        if (delay === undefined) break;
        await sleep(delay);
        continue;
      }

      if (response.ok) {
        const data = (await response.json()) as {
          candidates?: { content?: LlmContent; finishReason?: string }[];
          usageMetadata?: {
            promptTokenCount?: number;
            candidatesTokenCount?: number;
          };
        };
        const candidate = data.candidates?.[0];
        if (!candidate?.content?.parts?.length) {
          throw new GeminiLlmError(
            `empty model response (${candidate?.finishReason ?? 'no candidate'})`,
          );
        }
        return {
          content: { role: 'model', parts: candidate.content.parts },
          usage: {
            inputTokens: data.usageMetadata?.promptTokenCount ?? 0,
            outputTokens: data.usageMetadata?.candidatesTokenCount ?? 0,
          },
        };
      }

      // Never include the response body: it can echo request content.
      lastError = new GeminiLlmError(
        `Gemini HTTP ${response.status}`,
        response.status,
      );
      if (![429, 500, 503].includes(response.status)) throw lastError;
      const delay = this.retryDelays[attempt];
      if (delay === undefined) break;
      await sleep(delay);
    }
    throw lastError ?? new GeminiLlmError('Gemini request failed');
  }
}
