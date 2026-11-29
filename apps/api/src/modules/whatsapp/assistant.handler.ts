import type { FastifyBaseLogger } from 'fastify';
import { runAssistantTurn } from '../ai-assistant/orchestrator';
import { buildSystemPrompt } from '../ai-assistant/system-prompt';
import type { ToolContext, ToolRegistry } from '../ai-assistant/tool-registry';
import type { LlmClient, LlmContent } from '../ai-assistant/types';
import type { AccessService, IdentityStore } from './identity';
import type { OnboardingService } from './onboarding/service';
import type { ReplySender } from './reply-sender';
import type { StoredMessage, WhatsAppStore } from './whatsapp.repository';

export const REPLIES = {
  unknownNumber:
    'Welcome to Billing Baba! I could not find an account for this number. Sign-up on WhatsApp is coming soon. For now, download the Billing Baba app from billingbaba.com and register with this number.',
  accessDisabled:
    'WhatsApp access is switched off for this number. Please contact Billing Baba support to turn it on again.',
  notOwner:
    'Billing Baba AI is available only to business owners. Please ask the business owner to message this number.',
  notLicensed:
    'Billing Baba AI is available on paid plans. Please choose or renew a plan in the Billing Baba app (Settings > Plans & Pricing) and message me again.',
  media:
    'I can read text messages for now. Photos, PDFs and voice notes are coming soon. Please type your request.',
  trouble: 'I am having trouble right now. Please try again in a minute.',
  stopped:
    'WhatsApp access has been switched off for this number. Your Billing Baba data is unchanged. Contact support to turn it on again.',
} as const;

export type AssistantDeps = {
  access: AccessService;
  identity: Pick<
    IdentityStore,
    'setActiveBusiness' | 'revokeIdentity' | 'listOwnedBusinesses'
  >;
  store: Pick<WhatsAppStore, 'getRecentTurns'>;
  send: ReplySender;
  llm: LlmClient;
  /** Tools for one conversation (licence/role guard lives inside the registry). */
  buildRegistry: (ctx: ToolContext) => ToolRegistry;
  /** When set, new numbers and unpaid accounts are guided through sign-up and payment. */
  onboarding?: OnboardingService;
  now?: () => Date;
  historyTurns?: number;
};

const STOP = /^\s*(stop|unlink|stop whatsapp)\s*$/i;
const SWITCH = /^\s*switch(?:\s+(?:business\s+)?(\d{1,2}))?\s*$/i;
const NUMBER = /^\s*(\d{1,2})\s*$/;

function businessMenu(businesses: { name: string }[]): string {
  const lines = businesses.map((b, i) => `${i + 1}. ${b.name}`).join('\n');
  return `Which business do you want to use?\n${lines}\nReply with the number (for example: switch 2).`;
}

/** Turns stored text messages into model history (alternating, starting with the user). */
export function toHistory(
  turns: { direction: 'inbound' | 'outbound'; body: string }[],
): LlmContent[] {
  const out: LlmContent[] = [];
  for (const turn of turns) {
    const role = turn.direction === 'inbound' ? 'user' : 'model';
    const last = out.at(-1);
    if (last && last.role === role) {
      last.parts.push({ text: turn.body });
    } else {
      out.push({ role, parts: [{ text: turn.body }] });
    }
  }
  while (out[0]?.role === 'model') out.shift();
  return out;
}

export function createAssistantHandler(deps: AssistantDeps) {
  const now = deps.now ?? (() => new Date());

  return async function handle(
    message: StoredMessage,
    { log }: { log: FastifyBaseLogger },
  ): Promise<void> {
    const phone = message.phoneE164;
    const text = message.body?.trim() ?? '';
    const reply = (body: string) => deps.send(phone, body);
    const replyAll = async (bodies: string[]) => {
      for (const body of bodies) await reply(body);
    };

    // Opt-out works even for numbers that are not otherwise allowed.
    if (STOP.test(text)) {
      await deps.identity.revokeIdentity(phone);
      return reply(REPLIES.stopped);
    }

    // Someone in the middle of sign-up or paying for a plan continues that conversation.
    if (deps.onboarding) {
      const replies = await deps.onboarding.handle(phone, text);
      if (replies) return replyAll(replies);
    }

    const decision = await deps.access.resolve(phone);

    switch (decision.kind) {
      case 'unknown_number':
        if (deps.onboarding) {
          return replyAll(
            await deps.onboarding.start(phone, { kind: 'new_number' }),
          );
        }
        return reply(REPLIES.unknownNumber);
      case 'access_disabled':
        return reply(REPLIES.accessDisabled);
      case 'not_owner':
        if (deps.onboarding) {
          return replyAll(
            await deps.onboarding.start(phone, {
              kind: 'account_without_business',
              accountId: decision.accountId,
            }),
          );
        }
        return reply(REPLIES.notOwner);
      case 'not_licensed':
        if (deps.onboarding) {
          return replyAll(
            await deps.onboarding.start(phone, {
              kind: 'unlicensed_owner',
              accountId: decision.accountId,
            }),
          );
        }
        return reply(REPLIES.notLicensed);
      case 'needs_business_choice': {
        const pick = NUMBER.exec(text)?.[1] ?? SWITCH.exec(text)?.[1];
        const chosen = pick ? decision.businesses[Number(pick) - 1] : undefined;
        if (!chosen) return reply(businessMenu(decision.businesses));
        await deps.identity.setActiveBusiness(phone, chosen.id);
        return reply(`Using ${chosen.name}. How can I help?`);
      }
      case 'allowed':
        break;
    }

    // Allowed owner from here on.
    const switchMatch = SWITCH.exec(text);
    if (switchMatch) {
      const businesses = await deps.identity.listOwnedBusinesses(
        decision.accountId,
      );
      if (businesses.length < 2) {
        return reply(`You have one business: ${decision.businessName}.`);
      }
      const chosen = switchMatch[1]
        ? businesses[Number(switchMatch[1]) - 1]
        : undefined;
      if (!chosen) return reply(businessMenu(businesses));
      await deps.identity.setActiveBusiness(phone, chosen.id);
      return reply(`Switched to ${chosen.name}. How can I help?`);
    }

    if (!text) return reply(REPLIES.media);

    const ctx: ToolContext = {
      accountId: decision.accountId,
      businessId: decision.businessId,
      role: 'owner',
    };
    const turns = await deps.store.getRecentTurns(
      phone,
      deps.historyTurns ?? 12,
      message.id,
    );

    let answer: string;
    try {
      const result = await runAssistantTurn({
        llm: deps.llm,
        registry: deps.buildRegistry(ctx),
        system: buildSystemPrompt({
          businessName: decision.businessName,
          now: now(),
        }),
        history: toHistory(turns),
        userText: text,
        ctx,
      });
      answer = result.reply;
      log.info(
        {
          tools: result.toolCalls.map((t) => t.name),
          llmCalls: result.usage.llmCalls,
        },
        'assistant turn',
      );
    } catch (error) {
      // Answer the user instead of retrying the whole job (which could repeat tool calls).
      log.error(
        { reason: error instanceof Error ? error.message : 'unknown' },
        'assistant turn failed',
      );
      answer = REPLIES.trouble;
    }
    await reply(answer);
  };
}
