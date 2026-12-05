import { describe, expect, test } from 'bun:test';
import { z } from 'zod';
import {
  FALLBACK_REPLY,
  runAssistantTurn,
} from '../../../src/modules/ai-assistant/orchestrator';
import {
  type ToolContext,
  ToolRegistry,
} from '../../../src/modules/ai-assistant/tool-registry';
import type {
  LlmClient,
  LlmContent,
} from '../../../src/modules/ai-assistant/types';

const ctx: ToolContext = {
  accountId: 'acc1',
  businessId: 'biz1',
  role: 'owner',
};
const usage = { inputTokens: 10, outputTokens: 5 };

function scripted(steps: LlmContent[]): LlmClient & { calls: number } {
  const llm = {
    calls: 0,
    async generate() {
      const content = steps[llm.calls] ?? steps.at(-1)!;
      llm.calls++;
      return { content, usage };
    },
  };
  return llm;
}
const say = (text: string): LlmContent => ({
  role: 'model',
  parts: [{ text }],
});
const call = (...calls: [string, Record<string, unknown>][]): LlmContent => ({
  role: 'model',
  parts: calls.map(([name, args]) => ({ functionCall: { name, args } })),
});

function registry(onRun?: (name: string) => void, licensed = true) {
  return new ToolRegistry(
    [
      {
        name: 'report_sales',
        description: 'sales',
        kind: 'read',
        input: z.object({ period: z.string() }).strict(),
        run: async () => {
          onRun?.('report_sales');
          return { total_sales: '125000' };
        },
      },
      {
        name: 'report_outstanding',
        description: 'due',
        kind: 'read',
        input: z.object({ kind: z.string() }).strict(),
        run: async () => {
          onRun?.('report_outstanding');
          return { total: '234500' };
        },
      },
    ],
    { isLicensed: async () => licensed },
  );
}

const run = (llm: LlmClient, reg = registry(), history: LlmContent[] = []) =>
  runAssistantTurn({
    llm,
    registry: reg,
    system: 'sys',
    history,
    userText: 'hi',
    ctx,
  });

describe('runAssistantTurn', () => {
  test('plain answer without tools', async () => {
    const res = await run(scripted([say('Hello!')]));
    expect(res.reply).toBe('Hello!');
    expect(res.toolCalls).toEqual([]);
    expect(res.usage).toEqual({
      inputTokens: 10,
      outputTokens: 5,
      llmCalls: 1,
    });
    expect(res.newMessages.map((m) => m.role)).toEqual(['user', 'model']);
  });

  test('tool call → result fed back → final answer', async () => {
    const ran: string[] = [];
    const llm = scripted([
      call(['report_sales', { period: 'this_month' }]),
      say('Sales: 125000'),
    ]);
    const res = await run(
      llm,
      registry((n) => ran.push(n)),
    );
    expect(ran).toEqual(['report_sales']);
    expect(res.reply).toBe('Sales: 125000');
    expect(res.toolCalls).toEqual([{ name: 'report_sales', ok: true }]);
    expect(llm.calls).toBe(2);
    const toolMsg = res.newMessages.find((m) =>
      m.parts.some((p) => 'functionResponse' in p),
    );
    expect(JSON.stringify(toolMsg)).toContain('125000');
  });

  test('several calls in one step all run', async () => {
    const ran: string[] = [];
    const llm = scripted([
      call(
        ['report_sales', { period: 'today' }],
        ['report_outstanding', { kind: 'receivable' }],
      ),
      say('done'),
    ]);
    const res = await run(
      llm,
      registry((n) => ran.push(n)),
    );
    expect(ran.sort()).toEqual(['report_outstanding', 'report_sales']);
    expect(res.toolCalls).toHaveLength(2);
    expect(llm.calls).toBe(2);
  });

  test('tool errors are returned to the model, not thrown', async () => {
    const llm = scripted([
      call(['report_sales', { wrong: 1 }]),
      say('I could not fetch that.'),
    ]);
    const res = await run(llm);
    expect(res.toolCalls).toEqual([{ name: 'report_sales', ok: false }]);
    expect(res.reply).toBe('I could not fetch that.');
  });

  test('unlicensed accounts get errors from every tool', async () => {
    const llm = scripted([
      call(['report_sales', { period: 'today' }]),
      say('Licence needed.'),
    ]);
    const res = await run(llm, registry(undefined, false));
    expect(res.toolCalls).toEqual([{ name: 'report_sales', ok: false }]);
  });

  test('stops after maxSteps with a safe fallback', async () => {
    const llm = scripted([call(['report_sales', { period: 'today' }])]); // loops forever
    const res = await runAssistantTurn({
      llm,
      registry: registry(),
      system: 's',
      history: [],
      userText: 'x',
      ctx,
      maxSteps: 3,
    });
    expect(llm.calls).toBe(3);
    expect(res.reply).toBe(FALLBACK_REPLY);
  });

  test('empty model text falls back', async () => {
    const res = await run(scripted([say('   ')]));
    expect(res.reply).toBe(FALLBACK_REPLY);
  });

  test('history is passed to the model before the new message', async () => {
    let seen: LlmContent[] = [];
    const llm: LlmClient = {
      async generate(i) {
        seen = [...i.contents];
        return { content: say('ok'), usage };
      },
    };
    await run(llm, registry(), [say('earlier')]);
    expect(seen).toHaveLength(2);
    expect(JSON.stringify(seen[0])).toContain('earlier');
    expect(JSON.stringify(seen[1])).toContain('hi');
  });
});
