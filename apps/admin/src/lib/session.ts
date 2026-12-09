import "server-only";
import { cookies } from "next/headers";

export const SESSION_COOKIE = "bb_admin";

const secure = process.env.NODE_ENV === "production";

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
  // Clear the cookie left over from the removed two-factor step.
  jar.delete("bb_admin_pending");
}
