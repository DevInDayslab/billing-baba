import { createHash, randomInt } from 'node:crypto';
import { type IdentityStore, MAX_LINKED_NUMBERS } from './identity';

/** Link codes and what the database must provide for them. */
export interface LinkStore {
  /** Replaces any earlier unused code for the account. */
  createLinkCode(
    accountId: string,
    codeHash: string,
    expiresAt: Date,
  ): Promise<void>;
  /** The unused, unexpired code with this hash, if any. */
  findLinkCodeByHash(
    codeHash: string,
    now: Date,
  ): Promise<{ id: string; accountId: string } | null>;
  consumeLinkCode(codeId: string): Promise<void>;
}

const CODE_TTL_MS = 10 * 60_000;
const MAX_FAILURES = 5;
const FAILURE_WINDOW_MS = 60 * 60_000;

export const hashCode = (code: string) =>
  createHash('sha256').update(`bb-wa-link:${code}`).digest('hex');

/** "LINK 12345678", "link-12345678" → "12345678". */
export function parseLinkCommand(
  text: string | null | undefined,
): string | null {
  const m = /^\s*link[\s:-]*(\d{8})\s*$/i.exec(text ?? '');
  return m?.[1] ?? null;
}

export type CreateCodeResult =
  | {
      kind: 'created';
      code: string;
      expiresAt: Date;
      linked: number;
      max: number;
    }
  | { kind: 'limit_reached'; max: number };

export type RedeemResult =
  | { kind: 'linked'; accountId: string }
  | { kind: 'invalid_code' }
  | { kind: 'too_many_attempts' }
  | { kind: 'limit_reached'; max: number }
  | { kind: 'already_linked_elsewhere' };

/**
 * Links an extra WhatsApp number to an account. The owner creates an 8-digit
 * code in the app (proof they control the account) and sends it from the new
 * number (proof they control that number). At most MAX_LINKED_NUMBERS numbers
 * per account, the registered number included.
 */
export class LinkService {
  /** Failed attempts per sender (this process): a guess budget, not a security boundary on its own. */
  private readonly failures = new Map<string, number[]>();

  constructor(
    private readonly links: LinkStore,
    private readonly identities: Pick<
      IdentityStore,
      'listIdentities' | 'findActiveIdentity' | 'activateIdentity'
    >,
    private readonly now: () => Date = () => new Date(),
  ) {}

  async createCode(accountId: string): Promise<CreateCodeResult> {
    const linked = (await this.identities.listIdentities(accountId)).length;
    if (linked >= MAX_LINKED_NUMBERS)
      return { kind: 'limit_reached', max: MAX_LINKED_NUMBERS };
    const code = String(randomInt(0, 100_000_000)).padStart(8, '0');
    const expiresAt = new Date(this.now().getTime() + CODE_TTL_MS);
    await this.links.createLinkCode(accountId, hashCode(code), expiresAt);
    return {
      kind: 'created',
      code,
      expiresAt,
      linked,
      max: MAX_LINKED_NUMBERS,
    };
  }

  async redeem(phoneE164: string, code: string): Promise<RedeemResult> {
    const now = this.now();
    const recent = (this.failures.get(phoneE164) ?? []).filter(
      (t) => now.getTime() - t < FAILURE_WINDOW_MS,
    );
    if (recent.length >= MAX_FAILURES) return { kind: 'too_many_attempts' };

    const record = await this.links.findLinkCodeByHash(hashCode(code), now);
    if (!record) {
      this.failures.set(phoneE164, [...recent, now.getTime()]);
      return { kind: 'invalid_code' };
    }

    // A number that already belongs to another account must be unlinked there first.
    const existing = await this.identities.findActiveIdentity(phoneE164);
    if (existing && existing.accountId !== record.accountId)
      return { kind: 'already_linked_elsewhere' };

    const linked = await this.identities.listIdentities(record.accountId);
    const alreadyThisAccount = linked.some((i) => i.phoneE164 === phoneE164);
    if (!alreadyThisAccount && linked.length >= MAX_LINKED_NUMBERS) {
      return { kind: 'limit_reached', max: MAX_LINKED_NUMBERS };
    }

    await this.links.consumeLinkCode(record.id);
    if (!alreadyThisAccount)
      await this.identities.activateIdentity(phoneE164, record.accountId);
    this.failures.delete(phoneE164);
    return { kind: 'linked', accountId: record.accountId };
  }
}
