import { randomBytes } from 'node:crypto';

/**
 * Short-lived links that stand for a long signed storage URL (those are too long to put in our own URL).
 * Kept in memory: the worker that makes them and the route that serves them run in the same process,
 * and a link only needs to live for a few minutes.
 */
const links = new Map<string, { url: string; expiresAt: number }>();
const MAX_LINKS = 2000;

export function createShortLink(
  url: string,
  ttlMs = 15 * 60_000,
  now = Date.now(),
): string {
  for (const [id, v] of links) if (v.expiresAt <= now) links.delete(id);
  while (links.size >= MAX_LINKS) {
    const oldest = links.keys().next().value;
    if (oldest === undefined) break;
    links.delete(oldest);
  }
  const id = randomBytes(18).toString('base64url');
  links.set(id, { url, expiresAt: now + ttlMs });
  return id;
}

export function resolveShortLink(id: string, now = Date.now()): string | null {
  const v = links.get(id);
  if (!v || v.expiresAt <= now) {
    links.delete(id);
    return null;
  }
  return v.url;
}
