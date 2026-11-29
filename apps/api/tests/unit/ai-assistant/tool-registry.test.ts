import { describe, expect, test } from 'bun:test';
import { z } from 'zod';
import {
  type AuditEvent,
  type ToolContext,
  type ToolDefinition,
  ToolRegistry,
  toToolSchema,
} from '../../../src/modules/ai-assistant/tool-registry';

const ctx: ToolContext = {
  accountId: 'acc1',
  businessId: 'biz1',
  role: 'owner',
};

const searchParties: ToolDefinition = {
  name: 'search_parties',
  description: 'Find parties',
  kind: 'read',
  input: z.object({ query: z.string().min(1) }).strict(),
  run: async (c, args) => ({
    seenBusiness: c.businessId,
    query: (args as { query: string }).query,
  }),
};

function make(opts?: {
  licensed?: boolean;
  max?: number;
  now?: () => number;
  tools?: ToolDefinition[];
}) {
  const audit: AuditEvent[] = [];
  const registry = new ToolRegistry(
    opts?.tools ?? [searchParties],
    {
      isLicensed: async () => opts?.licensed ?? true,
      maxCallsPerMinute: opts?.max,
      now: opts?.now,
    },
    (e) => audit.push(e),
  );
  return { registry, audit };
}

describe('ToolRegistry', () => {
  test('runs a tool with the business from the context, not the model', async () => {
    const { registry, audit } = make();
    const res = await registry.execute(
      'search_parties',
      { query: 'sharma' },
      ctx,
    );
    expect(res).toEqual({
      ok: true,
      result: { seenBusiness: 'biz1', query: 'sharma' },
    });
    expect(audit).toEqual([
      {
        tool: 'search_parties',
        accountId: 'acc1',
        businessId: 'biz1',
        ok: true,
      },
    ]);
  });

  test('model-supplied business_id / account_id are rejected', async () => {
    const { registry } = make();
    for (const extra of [{ business_id: 'other' }, { account_id: 'other' }]) {
      const res = await registry.execute(
        'search_parties',
        { query: 'x', ...extra },
        ctx,
      );
      expect(res.ok).toBe(false);
      if (!res.ok) expect(res.error.code).toBe('INVALID_ARGUMENTS');
    }
  });

  test('invalid arguments and unknown tools', async () => {
    const { registry } = make();
    const bad = await registry.execute('search_parties', { query: '' }, ctx);
    expect(!bad.ok && bad.error.code).toBe('INVALID_ARGUMENTS');
    const unknown = await registry.execute('delete_everything', {}, ctx);
    expect(!unknown.ok && unknown.error.code).toBe('UNKNOWN_TOOL');
  });

  test('non-owner is refused before anything runs', async () => {
    let ran = false;
    const { registry } = make({
      tools: [
        {
          ...searchParties,
          run: async () => {
            ran = true;
            return {};
          },
        },
      ],
    });
    const res = await registry.execute(
      'search_parties',
      { query: 'x' },
      { ...ctx, role: 'staff' as never },
    );
    expect(!res.ok && res.error.code).toBe('FORBIDDEN');
    expect(ran).toBe(false);
  });

  test('unlicensed account is refused', async () => {
    const { registry } = make({ licensed: false });
    const res = await registry.execute('search_parties', { query: 'x' }, ctx);
    expect(!res.ok && res.error.code).toBe('LICENSE_REQUIRED');
  });

  test('rate limit per account, resets after a minute', async () => {
    let t = 1_000_000;
    const { registry } = make({ max: 2, now: () => t });
    expect(
      (await registry.execute('search_parties', { query: 'a' }, ctx)).ok,
    ).toBe(true);
    expect(
      (await registry.execute('search_parties', { query: 'a' }, ctx)).ok,
    ).toBe(true);
    const limited = await registry.execute(
      'search_parties',
      { query: 'a' },
      ctx,
    );
    expect(!limited.ok && limited.error.code).toBe('RATE_LIMITED');
    // another account is unaffected
    expect(
      (
        await registry.execute(
          'search_parties',
          { query: 'a' },
          { ...ctx, accountId: 'acc2' },
        )
      ).ok,
    ).toBe(true);
    t += 61_000;
    expect(
      (await registry.execute('search_parties', { query: 'a' }, ctx)).ok,
    ).toBe(true);
  });

  test('tool errors become structured results, with a code when provided', async () => {
    const boom: ToolDefinition = {
      ...searchParties,
      name: 'boom',
      run: async () => {
        throw Object.assign(new Error('Party not found'), {
          code: 'NOT_FOUND',
        });
      },
    };
    const { registry, audit } = make({ tools: [boom] });
    const res = await registry.execute('boom', { query: 'x' }, ctx);
    expect(res).toEqual({
      ok: false,
      error: { code: 'NOT_FOUND', message: 'Party not found' },
    });
    expect(audit[0]?.ok).toBe(false);
  });

  test('duplicate tool names are rejected', () => {
    expect(() => make({ tools: [searchParties, searchParties] })).toThrow(
      'duplicate',
    );
  });
});

describe('toToolSchema: only keys Gemini accepts', () => {
  test('positive numbers, bounds and lengths survive; unsupported keys are dropped', () => {
    const schema = toToolSchema(
      z
        .object({
          q: z.number().positive().max(10),
          name: z.string().min(2).max(5),
          tags: z.array(z.string()).min(1).max(3),
        })
        .strict(),
    );
    const props = schema.properties as Record<string, Record<string, unknown>>;
    expect(props.q).toMatchObject({ type: 'NUMBER', minimum: 0, maximum: 10 });
    expect(props.name).toMatchObject({ minLength: 2, maxLength: 5 });
    expect(props.tags).toMatchObject({ minItems: 1, maxItems: 3 });
    const text = JSON.stringify(schema);
    for (const bad of [
      'exclusiveMinimum',
      'additionalProperties',
      '$schema',
      'default',
      'pattern',
    ]) {
      expect(text).not.toContain(bad);
    }
  });
});

describe('toToolSchema', () => {
  test('produces the Gemini subset', () => {
    const schema = toToolSchema(
      z
        .object({
          party_id: z.string().describe('party id'),
          quantity: z.number(),
          kind: z.enum(['receivable', 'payable']),
          lines: z.array(
            z.object({ item_id: z.string(), rate: z.number().optional() }),
          ),
        })
        .strict(),
    );
    expect(schema.type).toBe('OBJECT');
    expect(schema.properties?.party_id).toMatchObject({
      type: 'STRING',
      description: 'party id',
    });
    expect(schema.properties?.quantity?.type).toBe('NUMBER');
    expect(schema.properties?.kind).toMatchObject({
      type: 'STRING',
      enum: ['receivable', 'payable'],
    });
    expect(schema.properties?.lines?.items?.properties?.item_id?.type).toBe(
      'STRING',
    );
    expect(schema.properties?.lines?.items?.required).toEqual(['item_id']);
    expect(schema.required).toEqual(['party_id', 'quantity', 'kind', 'lines']);
    expect(JSON.stringify(schema)).not.toContain('additionalProperties');
    expect(JSON.stringify(schema)).not.toContain('$schema');
  });
});
