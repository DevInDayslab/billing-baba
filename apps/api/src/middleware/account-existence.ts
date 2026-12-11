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

const knownAccounts = new Map<string, number>();

/** The error every device gets once its account has been deleted. */
export function accountDeletedError(): AppError {
  return new AppError(
    'ACCOUNT_DELETED',
    'This account has been deleted.',
    401,
  );
}

/** Drops [accountId] from the cache, e.g. right after it was deleted. */
export function forgetKnownAccount(accountId: string): void {
  knownAccounts.delete(accountId);
}

/** Test hook. */
export function resetKnownAccounts(): void {
  knownAccounts.clear();
}

/**
 * Throws ACCOUNT_DELETED when the account no longer exists. Fails open when
 * the database is unavailable: the request then fails (or not) exactly as it
 * would have without this check.
 */
export async function assertAccountExists(accountId: string): Promise<void> {
  if (!UUID_RE.test(accountId)) return;

  const checkedAt = knownAccounts.get(accountId);
  if (checkedAt !== undefined && Date.now() - checkedAt < KNOWN_ACCOUNT_TTL_MS) {
    return;
  }

  const db = getDb();
  if (!db) return;

  let exists: boolean;
  try {
    const [row] = await db
      .select({ id: accounts.id })
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);
    exists = row != null;
  } catch {
    return;
  }

  if (!exists) {
    knownAccounts.delete(accountId);
    throw accountDeletedError();
  }

  if (knownAccounts.size >= MAX_KNOWN_ACCOUNTS) {
    knownAccounts.clear();
  }
  knownAccounts.set(accountId, Date.now());
}
