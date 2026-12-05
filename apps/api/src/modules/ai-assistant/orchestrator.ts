import type { ToolContext, ToolRegistry } from './tool-registry';
import type { LlmClient, LlmContent, LlmPart } from './types';

export const FALLBACK_REPLY =
  'Sorry, I could not complete that. Please try again or rephrase your request.';

export type TurnResult = {
  reply: string;
  /** New messages to append to the conversation history. */
  newMessages: LlmContent[];
  toolCalls: { name: string; ok: boolean }[];
  usage: { inputTokens: number; outputTokens: number; llmCalls: number };
};

/**
 * One owner message → tool loop → final text. The model only ever sees tool
 * results; every tool call is checked by the registry (role, licence, rate
 * limit, strict arguments) before any service runs.
 */
export async function runAssistantTurn(input: {
  llm: LlmClient;
  registry: ToolRegistry;
  system: string;
  history: LlmContent[];
  userText: string;
  ctx: ToolContext;
  maxSteps?: number;
}): Promise<TurnResult> {
  const maxSteps = input.maxSteps ?? 6;
  const userMessage: LlmContent = {
    role: 'user',
    parts: [{ text: input.userText }],
  };
  const contents: LlmContent[] = [...input.history, userMessage];
  const newMessages: LlmContent[] = [userMessage];
  const toolCalls: TurnResult['toolCalls'] = [];
  const usage = { inputTokens: 0, outputTokens: 0, llmCalls: 0 };
  const tools = input.registry.declarations();

  for (let step = 0; step < maxSteps; step++) {
    const { content, usage: u } = await input.llm.generate({
      system: input.system,
      contents,
      tools,
    });
    usage.inputTokens += u.inputTokens;
    usage.outputTokens += u.outputTokens;
    usage.llmCalls += 1;
    contents.push(content);
    newMessages.push(content);

    const calls = content.parts.filter(
      (p): p is Extract<LlmPart, { functionCall: unknown }> =>
        'functionCall' in p,
    );
    if (calls.length === 0) {
      const text = content.parts
        .map((p) => ('text' in p ? p.text : ''))
        .join('')
        .trim();
      return { reply: text || FALLBACK_REPLY, newMessages, toolCalls, usage };
    }

    // Independent calls in one step run in parallel (latency).
    const results = await Promise.all(
      calls.map(async (part) => {
        const { name, args } = part.functionCall;
        const result = await input.registry.execute(name, args, input.ctx);
        toolCalls.push({ name, ok: result.ok });
        return {
          functionResponse: {
            name,
            response: result.ok
              ? { result: result.result }
              : { error: result.error },
          },
        } as LlmPart;
      }),
    );
    const toolMessage: LlmContent = { role: 'user', parts: results };
    contents.push(toolMessage);
    newMessages.push(toolMessage);
  }

  return { reply: FALLBACK_REPLY, newMessages, toolCalls, usage };
}
