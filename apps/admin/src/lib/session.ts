import "server-only";
import { cookies } from "next/headers";

export const SESSION_COOKIE = "bb_admin";
export const PENDING_COOKIE = "bb_admin_pending";

const secure = process.env.NODE_ENV === "production";

export type PendingStep = { kind: "totp" | "setup"; token: string };

export async function getSessionToken(): Promise<string | null> {
  return (await cookies()).get(SESSION_COOKIE)?.value ?? null;
}

export async function setSessionToken(token: string, expiresAt: string) {
  const maxAge = Math.max(
    60,
    Math.floor((new Date(expiresAt).getTime() - Date.now()) / 1000),
  );
  (await cookies()).set(SESSION_COOKIE, token, {
    httpOnly: true,
    secure,
    sameSite: "strict",
    path: "/",
    maxAge,
  });
}

export async function clearSession() {
  const jar = await cookies();
  jar.delete(SESSION_COOKIE);
  jar.delete(PENDING_COOKIE);
}

export async function getPending(): Promise<PendingStep | null> {
  const raw = (await cookies()).get(PENDING_COOKIE)?.value;
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw) as PendingStep;
    return parsed.token && (parsed.kind === "totp" || parsed.kind === "setup")
      ? parsed
      : null;
  } catch {
    return null;
  }
}

export async function setPending(step: PendingStep) {
  (await cookies()).set(PENDING_COOKIE, JSON.stringify(step), {
    httpOnly: true,
    secure,
    sameSite: "strict",
    path: "/",
    maxAge: 10 * 60,
  });
}

export async function clearPending() {
  (await cookies()).delete(PENDING_COOKIE);
}
