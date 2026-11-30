import type { FastifyBaseLogger } from 'fastify';
import type { ConfirmationService } from '../ai-assistant/actions/confirmation';
import { runAssistantTurn } from '../ai-assistant/orchestrator';
import { buildSystemPrompt } from '../ai-assistant/system-prompt';
import type { ToolContext, ToolRegistry } from '../ai-assistant/tool-registry';
import type { LlmClient, LlmContent } from '../ai-assistant/types';
import type { UsageStore } from '../ai-assistant/usage';
import { type MediaIntake, readMediaRefs } from '../media/intake';
import type { DocumentSender } from './document-sender';
import type { AccessService, IdentityStore } from './identity';
import { MAX_LINKED_NUMBERS } from './identity';
import { type LinkService, parseLinkCommand } from './link';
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
  numberLimit: `This Billing Baba account already has ${MAX_LINKED_NUMBERS} WhatsApp numbers linked. Please remove one in the Billing Baba app (Settings > WhatsApp) and message me again.`,
  linkInvalid:
    'That code is not valid or has expired. Create a new code in the Billing Baba app (Settings > WhatsApp > Link a number) and send it here as LINK followed by the 8 digits.',
  linkLocked:
    'Too many wrong codes from this number. Please wait an hour and try again with a fresh code from the app.',
  linkElsewhere:
    'This number is already linked to a different Billing Baba account. Send UNLINK from this number first, then try again.',
  linkDone: (names: string) =>
    `Done! ✅ This number is now linked to your Billing Baba account${names}. You can ask me anything about your business here.`,
  dailyLimit:
    'You have used a lot of Billing Baba AI today, so I am pausing until tomorrow. You can still use the Billing Baba app as usual.',
  stopped:
    'WhatsApp access has been switched off for this number. Your Billing Baba data is unchanged. Contact support to turn it on again.',
} as const;

export type AssistantDeps = {
  access: AccessService;
  identity: Pick<
    IdentityStore,
    'setActiveBusiness' | 'revokeIdentity' | 'listOwnedBusinesses'
  >;
  store: Pick<WhatsAppStore, 'getRecentTurns'> &
    Partial<Pick<WhatsAppStore, 'setInboundBody'>>;
  send: ReplySender;
  llm: LlmClient;
  /** Tools for one conversation (licence/role guard lives inside the registry). */
  buildRegistry: (ctx: ToolContext) => ToolRegistry;
  /** When set, new numbers and unpaid accounts are guided through sign-up and payment. */
  onboarding?: OnboardingService;
  /** Links extra WhatsApp numbers with a code from the app. */
  link?: LinkService;
  /** Executes prepared invoices, quotations and parties after the owner confirms. */
  confirmation?: ConfirmationService;
  /** Sends the PDF of a document that was just created. */
  sendDocument?: DocumentSender;
  /** Reads voice notes, photos, PDFs and files the owner sends (omit to answer "text only"). */
  media?: MediaIntake;
  /** Records model usage per account and enforces a daily token cap (abuse and cost guard). */
  usage?: UsageStore;
  /** Tokens per account per day before the assistant pauses until tomorrow. Default 3,000,000. */
  dailyTokenCap?: number;
  now?: () => Date;
  historyTurns?: number;
};

/** Sign-up conversation lines (menus, prompts, button taps) that never belong in assistant history. */
const ONBOARDING_TURN =
  /^(register|existing|learn more|register my business|i use billing baba)$|welcome to billing baba|welcome back!|please type your reply|type cancel anytime|setup cancelled/i;

/** Notes stored as the body of a voice note or file so later turns know what it was. */
/** Sent to the model (not shown to the owner) after a new party or item was saved, so the original request carries on. */
const CONTINUE_PROMPT = (saved: string) =>
  `[System note, not from the owner] The owner just confirmed and it was saved: ${saved}\nIf the owner's earlier request in this conversation is still unfinished (for example a quotation, invoice or bill that needed this new party or item), carry on with it NOW: search again for the real records and prepare the next step. If a rate, quantity or other detail is still missing, ask one short question. If nothing is left to do, reply with exactly NOTHING_LEFT.`;

const SEND_WORDS = /bhej|send|forward|share|whatsapp kar|de do unko|usko do/i;

export const MEDIA_NOTE = /^\[(voice|file):/i;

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
    // Sign-up menus from before the owner was linked must not teach the model to answer with a welcome menu.
    if (ONBOARDING_TURN.test(turn.body.trim())) continue;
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
    // A retried job sees the note we stored for the media itself; that is not the owner's caption.
    const rawBody = message.body?.trim() ?? '';
    const text = MEDIA_NOTE.test(rawBody) ? '' : rawBody;
    const reply = (body: string) => deps.send(phone, body);
    const replyAll = async (bodies: string[]) => {
      for (const body of bodies) await reply(body);
    };

    // Opt-out works even for numbers that are not otherwise allowed.
    if (STOP.test(text)) {
      await deps.identity.revokeIdentity(phone);
      return reply(REPLIES.stopped);
    }

    // "LINK 12345678": connects this number to the owner's account (works for any number).
    const linkCode = deps.link ? parseLinkCommand(text) : null;
    if (deps.link && linkCode) {
      const result = await deps.link.redeem(phone, linkCode);
      switch (result.kind) {
        case 'linked': {
          await deps.onboarding?.cancel(phone);
          const owned = await deps.identity.listOwnedBusinesses(
            result.accountId,
          );
          const names =
            owned.length === 1 && owned[0] ? ` (${owned[0].name})` : '';
          return reply(REPLIES.linkDone(names));
        }
        case 'too_many_attempts':
          return reply(REPLIES.linkLocked);
        case 'limit_reached':
          return reply(REPLIES.numberLimit);
        case 'already_linked_elsewhere':
          return reply(REPLIES.linkElsewhere);
        default:
          return reply(REPLIES.linkInvalid);
      }
    }

    // Someone in the middle of sign-up or paying for a plan continues that conversation.
    // A number that is already a licensed owner never stays stuck in an old sign-up conversation.
    let decision = await deps.access.resolve(phone);
    if (deps.onboarding) {
      if (
        decision.kind === 'allowed' ||
        decision.kind === 'needs_business_choice'
      ) {
        await deps.onboarding.cancel(phone);
      } else {
        const replies = await deps.onboarding.handle(phone, text);
        if (replies) return replyAll(replies);
        decision = await deps.access.resolve(phone);
      }
    }

    switch (decision.kind) {
      case 'unknown_number':
        if (deps.onboarding) {
          const started = await deps.onboarding.start(phone, {
            kind: 'new_number',
          });
          // Someone tapping a button on an older welcome menu gets that answer, not the menu again.
          if (/^\s*(register|existing|learn more)\s*$/i.test(text)) {
            const answered = await deps.onboarding.handle(phone, text);
            if (answered) return replyAll(answered);
          }
          return replyAll(started);
        }
        return reply(REPLIES.unknownNumber);
      case 'access_disabled':
        return reply(REPLIES.accessDisabled);
      case 'number_limit':
        return reply(REPLIES.numberLimit);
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

    const mediaRefs = readMediaRefs(message.mediaJson);
    const hasMedia = message.numMedia > 0 && !!deps.media;
    if (!text && !hasMedia) return reply(REPLIES.media);

    let continueAfter: string | null = null;
    // An answer to a preview we just showed (Confirm / Edit / Cancel, typed or tapped).
    if (deps.confirmation && text && !hasMedia) {
      const outcome = await deps.confirmation.handle(phone, text);
      if (outcome) {
        await reply(outcome.reply);
        // The PDF follows the confirmation; if it cannot be sent the invoice is still created.
        if (outcome.kind === 'done' && outcome.document && deps.sendDocument) {
          const sentPdf = await deps.sendDocument(phone, {
            businessId: decision.businessId,
            accountId: decision.accountId,
            id: outcome.document.id,
            type: outcome.document.type,
            number: outcome.document.number,
            caption: `${outcome.document.number} - ${outcome.document.partyName}`,
            partyName: outcome.document.partyName,
          });
          if (!sentPdf) {
            await reply(
              `I could not attach the PDF right now. Say "send PDF ${outcome.document.number}" to get it.`,
            );
          }
        }
        // A payment changes the invoice's paid status: send the updated PDF.
        if (
          outcome.kind === 'done' &&
          outcome.settled?.length &&
          deps.sendDocument
        ) {
          for (const doc of outcome.settled) {
            const ok = await deps.sendDocument(phone, {
              businessId: decision.businessId,
              accountId: decision.accountId,
              id: doc.id,
              type: doc.type,
              number: doc.number,
              caption: `${doc.number} - ${doc.partyName} (updated with the payment)`,
              partyName: doc.partyName,
              fresh: true,
            });
            if (!ok)
              await reply(
                `I could not attach the updated PDF of ${doc.number}. Say "send PDF ${doc.number}" to get it.`,
              );
          }
        }
        // "…and send it to them": a created document is followed by the send step when the owner asked for it.
        let carryOn = outcome.kind === 'done' && Boolean(outcome.continues);
        if (outcome.kind === 'done' && outcome.document && !carryOn) {
          const asked = (await deps.store.getRecentTurns(phone, 6, message.id))
            .filter((t) => t.direction === 'inbound')
            .map((t) => t.body)
            .join(' ');
          carryOn = SEND_WORDS.test(asked);
        }
        if (!carryOn) return;
        continueAfter = outcome.reply;
      }
    }

    const ctx: ToolContext = {
      accountId: decision.accountId,
      businessId: decision.businessId,
      role: 'owner',
      phoneE164: phone,
    };
    const turns = await deps.store.getRecentTurns(
      phone,
      deps.historyTurns ?? 12,
      message.id,
    );

    // Cost and abuse guard: unlimited in normal use, but a runaway account is paused for the day.
    if (deps.usage) {
      const used = await deps.usage
        .tokensToday(decision.accountId)
        .catch(() => 0);
      if (used >= (deps.dailyTokenCap ?? 3_000_000))
        return reply(REPLIES.dailyLimit);
    }

    // Voice notes, photos, PDFs and files become text for the assistant (or are stored straight away).
    let userText = continueAfter ? CONTINUE_PROMPT(continueAfter) : text;
    let prefix = continueAfter ? 'Carrying on with your request:\n\n' : '';
    let extraUsage = { inputTokens: 0, outputTokens: 0 };
    if (deps.media && hasMedia) {
      try {
        const intake = await deps.media({
          phone,
          scope: {
            accountId: decision.accountId,
            businessId: decision.businessId,
          },
          media: mediaRefs,
          caption: text,
        });
        extraUsage = intake.usage;
        if (intake.kind === 'reply') {
          void deps.usage
            ?.record(decision.accountId, { ...extraUsage, llmCalls: 1 })
            .catch(() => {});
          return reply(intake.text);
        }
        userText = intake.userText;
        // Later turns ("inko bhi bhejo", "same party") need to know what this media said.
        const note = intake.heard
          ? `[Voice: ${intake.heard.slice(0, 400)}]`
          : `[File: ${intake.fileNote ?? 'document'}]${text ? ` ${text}` : ''}`;
        void deps.store.setInboundBody?.(message.id, note)?.catch(() => {});
        const lines: string[] = [...intake.notices];
        if (intake.heard)
          lines.push(`I heard: "${intake.heard.slice(0, 300)}"`);
        else if (intake.fromFile)
          lines.push('I read this from your file. Please check every detail:');
        prefix = lines.length ? `${lines.join('\n')}\n\n` : '';
      } catch (error) {
        log.error(
          { reason: error instanceof Error ? error.message : 'unknown' },
          'media intake failed',
        );
        return reply(REPLIES.trouble);
      }
    }

    const pendingBefore = deps.confirmation
      ? await deps.confirmation.pending(phone)
      : null;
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
        userText,
        ctx,
      });
      answer = result.reply;
      void deps.usage
        ?.record(decision.accountId, {
          ...result.usage,
          inputTokens: result.usage.inputTokens + extraUsage.inputTokens,
          outputTokens: result.usage.outputTokens + extraUsage.outputTokens,
        })
        .catch(() => {});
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

    // If the assistant prepared something this turn, show that exact preview with the buttons.
    if (deps.confirmation) {
      const pendingAfter = await deps.confirmation.pending(phone);
      if (pendingAfter && pendingAfter.id !== pendingBefore?.id) {
        const shown = `${prefix}${pendingAfter.previewText}`;
        if (deps.send.confirm) return deps.send.confirm(phone, shown);
        return reply(
          `${shown}\n\nReply 1 to confirm, 2 to change something, or 3 to cancel.`,
        );
      }
    }
    if (continueAfter && /NOTHING_LEFT/.test(answer)) return;
    await reply(`${prefix}${answer}`);
  };
}
