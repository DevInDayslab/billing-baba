import { eq } from 'drizzle-orm';
import { getDb } from '../db/client';
import { accounts } from '../db/schema/identity/tables';
import { AppError } from '../shared/errors/app-error';

/**
 * Access tokens are stateless and live for 15 minutes, so a device that is
 * still signed in when its account is deleted elsewhere would keep being let
 * in until the token expires. Every authenticated request therefore confirms
 * the account still exists; a confirmed account is remembered for a short
 * while so this costs at most one primary-key lookup per account per window.
 */
const KNOWN_ACCOUNT_TTL_MS = 30_000;
const MAX_KNOWN_ACCOUNTS = 10_000;
const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

type KnownAccount = {
  checkedAt: number;
  /** Set while the account waits out its deletion cooling-off period. */
  deletionRequestedAt: Date | null;
};

const knownAccounts = new Map<string, KnownAccount>();

/** The error every device gets once its account has been deleted. */
export function accountDeletedError(): AppError {
  return new AppError('ACCOUNT_DELETED', 'This account has been deleted.', 401);
}

/** Drops [accountId] from the cache, e.g. right after it was deleted. */
export function forgetKnownAccount(accountId: string): void {
  knownAccounts.delete(accountId);
}

/**
 * Records a deletion just requested (a date) or cancelled (null), so this
 * process applies it at once instead of after the cache window.
 */
export function rememberAccountDeletionState(
  accountId: string,
  deletionRequestedAt: Date | null,
): void {
  knownAccounts.set(accountId, { checkedAt: Date.now(), deletionRequestedAt });
}

/** Test hook. */
export function resetKnownAccounts(): void {
  knownAccounts.clear();
}

/**
 * Throws ACCOUNT_DELETED when the account no longer exists; otherwise returns
 * when its deletion was requested (null when none is pending). Fails open
 * when the database is unavailable: the request then fails (or not) exactly
 * as it would have without this check.
 */
export async function loadAccountAccessState(
  accountId: string,
): Promise<{ deletionRequestedAt: Date | null }> {
  if (!UUID_RE.test(accountId)) return { deletionRequestedAt: null };

  const known = knownAccounts.get(accountId);
  if (
    known !== undefined &&
    Date.now() - known.checkedAt < KNOWN_ACCOUNT_TTL_MS
  ) {
    return { deletionRequestedAt: known.deletionRequestedAt };
  }

  const db = getDb();
  if (!db) return { deletionRequestedAt: null };

  let row: { scheduledAt: Date | null; requestedAt: Date | null } | undefined;
  try {
    [row] = await db
      .select({
        scheduledAt: accounts.scheduledDeletionAt,
        requestedAt: accounts.deletionRequestedAt,
      })
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);
  } catch {
    return { deletionRequestedAt: known?.deletionRequestedAt ?? null };
  }

  if (!row) {
    knownAccounts.delete(accountId);
    throw accountDeletedError();
  }

  // A pending deletion always has a request date; older rows may lack one.
  const deletionRequestedAt = row.scheduledAt
    ? (row.requestedAt ?? new Date(0))
    : null;

  if (knownAccounts.size >= MAX_KNOWN_ACCOUNTS) {
    knownAccounts.clear();
  }
  knownAccounts.set(accountId, { checkedAt: Date.now(), deletionRequestedAt });
  return { deletionRequestedAt };
}

/** Throws ACCOUNT_DELETED when the account no longer exists. */
export async function assertAccountExists(accountId: string): Promise<void> {
  await loadAccountAccessState(accountId);
}
