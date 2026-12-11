import { randomBytes } from 'node:crypto';
import { eq, lt } from 'drizzle-orm';
import { getDb } from '../../db/client';
import { fileLinks } from '../../db/schema/whatsapp/tables';

/**
 * Short-lived links that stand for a long signed storage URL (those are too long for our own URL).
 * Stored in the database so any instance can serve them, and a restart does not break a link.
 * Falls back to memory when there is no database (tests).
 */
const memory = new Map<string, { url: string; expiresAt: number }>();

export async function createShortLink(
  url: string,
  ttlMs = 15 * 60_000,
  now = Date.now(),
): Promise<string> {
  const id = randomBytes(18).toString('base64url');
  const db = getDb();
  if (!db) {
    memory.set(id, { url, expiresAt: now + ttlMs });
    return id;
  }
  await db
    .insert(fileLinks)
    .values({ id, url, expiresAt: new Date(now + ttlMs) });
  // Tidy up old links now and then.
  if (Math.random() < 0.05)
    void db
      .delete(fileLinks)
      .where(lt(fileLinks.expiresAt, new Date(now)))
      .catch(() => {});
  return id;
}

const STORAGE_PREFIX = 'storage:';

/**
 * A long-lived link to a stored file: it keeps the storage key, not a signed URL,
 * so each open signs a fresh URL. Used where the link is tapped days later (template messages).
 */
export function createStorageShortLink(
  key: string,
  ttlMs: number,
  now = Date.now(),
): Promise<string> {
  return createShortLink(`${STORAGE_PREFIX}${key}`, ttlMs, now);
}

/** The storage key a resolved short link stands for, or null for an ordinary URL. */
export function storageKeyOf(target: string): string | null {
  return target.startsWith(STORAGE_PREFIX)
    ? target.slice(STORAGE_PREFIX.length)
    : null;
}

export async function resolveShortLink(
  id: string,
  now = Date.now(),
): Promise<string | null> {
  const db = getDb();
  if (!db) {
    const v = memory.get(id);
    return v && v.expiresAt > now ? v.url : null;
  }
  const [row] = await db
    .select({ url: fileLinks.url, expiresAt: fileLinks.expiresAt })
    .from(fileLinks)
    .where(eq(fileLinks.id, id))
    .limit(1);
  return row && row.expiresAt.getTime() > now ? row.url : null;
}
