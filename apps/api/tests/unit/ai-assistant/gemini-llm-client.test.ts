import { describe, expect, test } from 'bun:test';
import {
  GeminiLlmClient,
  GeminiLlmError,
} from '../../../src/modules/ai-assistant/gemini-llm-client';

const input = {
  system: 's',
  contents: [{ role: 'user' as const, parts: [{ text: 'hi' }] }],
  tools: [],
};
const ok = (parts: unknown[]) =>
  new Response(
    JSON.stringify({
      candidates: [{ content: { parts } }],
      usageMetadata: { promptTokenCount: 7, candidatesTokenCount: 3 },
    }),
    { status: 200 },
  );

describe('GeminiLlmClient', () => {
  test('sends the key as a header, thinking disabled, and parses the reply', async () => {
    let seen: { url: string; init: RequestInit } | undefined;
    const client = new GeminiLlmClient({
      apiKey: 'k',
      fetchImpl: (async (url: string, init: RequestInit) => {
        seen = { url, init };
        return ok([{ text: 'hello' }]);
      }) as never,
    });
    const res = await client.generate(input);
    expect(res.content.parts).toEqual([{ text: 'hello' }]);
    expect(res.usage).toEqual({ inputTokens: 7, outputTokens: 3 });
    expect(seen?.url).toContain('gemini-flash-latest:generateContent');
    expect(new Headers(seen?.init.headers).get('x-goog-api-key')).toBe('k');
    expect(seen?.url).not.toContain('key=');
    expect(
      JSON.parse(seen?.init.body as string).generationConfig.thinkingConfig,
    ).toEqual({ thinkingBudget: 0 });
  });

  test('retries transient errors then succeeds', async () => {
    let n = 0;
    const client = new GeminiLlmClient({
      apiKey: 'k',
      retryDelaysMs: [1, 1],
      fetchImpl: (async () =>
        ++n < 3
          ? new Response('busy', { status: 503 })
          : ok([{ text: 'fine' }])) as never,
    });
    expect((await client.generate(input)).content.parts).toEqual([
      { text: 'fine' },
    ]);
    expect(n).toBe(3);
  });

  test('does not retry client errors and never leaks the body', async () => {
    let n = 0;
    const client = new GeminiLlmClient({
      apiKey: 'k',
      retryDelaysMs: [1],
      fetchImpl: (async () => {
        n++;
        return new Response('secret request echo', { status: 400 });
      }) as never,
    });
    const err = await client.generate(input).catch((e) => e);
    expect(err).toBeInstanceOf(GeminiLlmError);
    expect(err.message).toBe('Gemini HTTP 400');
    expect(n).toBe(1);
  });

  test('gives up after the retries', async () => {
    const client = new GeminiLlmClient({
      apiKey: 'k',
      retryDelaysMs: [1],
      fetchImpl: (async () => new Response('x', { status: 429 })) as never,
    });
    await expect(client.generate(input)).rejects.toThrow('Gemini HTTP 429');
  });

  test('empty candidate is an error', async () => {
    const client = new GeminiLlmClient({
      apiKey: 'k',
      fetchImpl: (async () =>
        new Response(
          JSON.stringify({ candidates: [{ finishReason: 'SAFETY' }] }),
          { status: 200 },
        )) as never,
    });
    await expect(client.generate(input)).rejects.toThrow(
      'empty model response',
    );
  });
});

describe('media input', () => {
  test('inlineData parts and json mode are sent to Gemini', async () => {
    let body: Record<string, unknown> = {};
    const fetchImpl = (async (_u: string, init: RequestInit) => {
      body = JSON.parse(String(init.body));
      return new Response(
        JSON.stringify({
          candidates: [{ content: { role: 'model', parts: [{ text: '{}' }] } }],
        }),
      );
    }) as unknown as typeof fetch;
    const client = new GeminiLlmClient({ apiKey: 'k', fetchImpl });
    await client.generate({
      system: 's',
      tools: [],
      json: true,
      contents: [
        {
          role: 'user',
          parts: [{ inlineData: { mimeType: 'audio/ogg', data: 'AAAA' } }],
        },
      ],
    });
    const cfg = body.generationConfig as Record<string, unknown>;
    expect(cfg.responseMimeType).toBe('application/json');
    expect(cfg.thinkingConfig).toEqual({ thinkingBudget: 0 });
    expect(JSON.stringify(body.contents)).toContain('inlineData');
  });
});

describe('overload fallback', () => {
  test('switches to the fallback model after two overloaded answers', async () => {
    const urls: string[] = [];
    const bodies: string[] = [];
    const fetchImpl = (async (u: string, init: RequestInit) => {
      urls.push(u);
      bodies.push(String(init.body));
      if (urls.length < 3) return new Response('{}', { status: 503 });
      return new Response(
        JSON.stringify({
          candidates: [{ content: { role: 'model', parts: [{ text: 'ok' }] } }],
        }),
      );
    }) as unknown as typeof fetch;
    const client = new GeminiLlmClient({
      apiKey: 'k',
      fetchImpl,
      retryDelaysMs: [0, 0, 0],
    });
    await client.generate({ system: 's', tools: [], contents: [] });
    expect(urls[0]).toContain('gemini-flash-latest');
    expect(urls[2]).toContain('gemini-flash-lite-latest');
    expect(bodies[0]).toContain('thinkingBudget');
    expect(bodies[2]).not.toContain('thinkingBudget');
  });
});
