import { z } from 'zod';
import type { ToolDeclaration, ToolSchema } from './types';

export type ToolContext = {
  accountId: string;
  businessId: string;
  /** Only owners reach the assistant (decided in Phase 2 scope). */
  role: 'owner';
  /** The WhatsApp number of this conversation (needed by tools that prepare an action to confirm). */
  phoneE164?: string;
};

export type ToolDefinition<S extends z.ZodType = z.ZodType> = {
  name: string;
  description: string;
  /**
   * Parameters the MODEL may supply. Must be `.strict()` and must never contain
   * business_id / account_id: tenant identity always comes from ToolContext.
   */
  input: S;
  /** `read` returns data; `propose` only creates a pending action (nothing is saved until confirmed). */
  kind: 'read' | 'propose';
  run(ctx: ToolContext, args: z.infer<S>): Promise<unknown>;
};

export type ToolResult =
  | { ok: true; result: unknown }
  | { ok: false; error: { code: string; message: string } };

export type ToolGuardDeps = {
  /** Fresh licence check (services called by tools do NOT check licence themselves). */
  isLicensed(accountId: string): Promise<boolean>;
  /** Max tool executions per account per minute (abuse protection, not a product cap). */
  maxCallsPerMinute?: number;
  now?: () => number;
};

export type AuditEvent = {
  tool: string;
  accountId: string;
  businessId: string;
  ok: boolean;
  errorCode?: string;
};

/** Converts a zod object schema into the JSON-schema subset Gemini accepts. */
export function toToolSchema(schema: z.ZodType): ToolSchema {
  const raw = z.toJSONSchema(schema) as Record<string, unknown>;
  return convert(raw) as ToolSchema;
}

/** Only these JSON-schema keys are understood by Gemini; anything else makes the whole request fail. */
const ALLOWED_KEYS = new Set([
  'type',
  'description',
  'properties',
  'items',
  'required',
  'enum',
  'minimum',
  'maximum',
  'minItems',
  'maxItems',
  'minLength',
  'maxLength',
  'format',
  'nullable',
]);

function convert(node: unknown): unknown {
  if (Array.isArray(node)) return node.map(convert);
  if (!node || typeof node !== 'object') return node;
  const input = node as Record<string, unknown>;
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(input)) {
    if (key === 'exclusiveMinimum' && typeof value === 'number') {
      // z.number().positive(): closest supported rule (the tools re-check > 0 themselves).
      out.minimum ??= value;
    } else if (!ALLOWED_KEYS.has(key)) {
    } else if (key === 'type' && typeof value === 'string') {
      out.type = value.toUpperCase();
    } else if (key === 'properties' && value && typeof value === 'object') {
      out.properties = Object.fromEntries(
        Object.entries(value as Record<string, unknown>).map(([k, v]) => [
          k,
          convert(v),
        ]),
      );
    } else {
      out[key] = convert(value);
    }
  }
  return out;
}

export class ToolRegistry {
  private readonly byName = new Map<string, ToolDefinition>();
  private readonly calls = new Map<string, number[]>();

  constructor(
    tools: ToolDefinition[],
    private readonly guard: ToolGuardDeps,
    private readonly onAudit: (event: AuditEvent) => void = () => {},
  ) {
    for (const tool of tools) {
      if (this.byName.has(tool.name))
        throw new Error(`duplicate tool ${tool.name}`);
      this.byName.set(tool.name, tool);
    }
  }

  declarations(): ToolDeclaration[] {
    return [...this.byName.values()].map((tool) => {
      const parameters = toToolSchema(tool.input);
      const hasArgs = Object.keys(parameters.properties ?? {}).length > 0;
      return {
        name: tool.name,
        description: tool.description,
        ...(hasArgs ? { parameters } : {}),
      };
    });
  }

  async execute(
    name: string,
    rawArgs: unknown,
    ctx: ToolContext,
  ): Promise<ToolResult> {
    const fail = (code: string, message: string): ToolResult => {
      this.onAudit({
        tool: name,
        accountId: ctx.accountId,
        businessId: ctx.businessId,
        ok: false,
        errorCode: code,
      });
      return { ok: false, error: { code, message } };
    };

    const tool = this.byName.get(name);
    if (!tool) return fail('UNKNOWN_TOOL', `No tool named ${name}`);

    // Guard order: role → licence → rate limit → input validation → run.
    if (ctx.role !== 'owner')
      return fail(
        'FORBIDDEN',
        'Only the business owner can use this assistant',
      );
    if (!(await this.guard.isLicensed(ctx.accountId))) {
      return fail('LICENSE_REQUIRED', 'An active paid licence is required');
    }
    if (!this.withinRateLimit(ctx.accountId)) {
      return fail('RATE_LIMITED', 'Too many requests, please wait a moment');
    }

    const parsed = tool.input.safeParse(rawArgs ?? {});
    if (!parsed.success) {
      const issue = parsed.error.issues[0];
      return fail(
        'INVALID_ARGUMENTS',
        `${issue?.path.join('.') || 'arguments'}: ${issue?.message ?? 'invalid'}`,
      );
    }

    try {
      const result = await tool.run(ctx, parsed.data);
      this.onAudit({
        tool: name,
        accountId: ctx.accountId,
        businessId: ctx.businessId,
        ok: true,
      });
      return { ok: true, result };
    } catch (error) {
      const code = (error as { code?: unknown })?.code;
      return fail(
        typeof code === 'string' ? code : 'TOOL_ERROR',
        error instanceof Error ? error.message.slice(0, 200) : 'Tool failed',
      );
    }
  }

  private withinRateLimit(accountId: string): boolean {
    const limit = this.guard.maxCallsPerMinute ?? 60;
    const now = (this.guard.now ?? Date.now)();
    const recent = (this.calls.get(accountId) ?? []).filter(
      (t) => now - t < 60_000,
    );
    if (recent.length >= limit) {
      this.calls.set(accountId, recent);
      return false;
    }
    recent.push(now);
    this.calls.set(accountId, recent);
    return true;
  }
}
