"use server";

import QRCode from "qrcode";
import { redirect } from "next/navigation";
import { apiSend, errorMessage } from "@/lib/api";
import {
  clearPending,
  clearSession,
  getPending,
  setPending,
  setSessionToken,
} from "@/lib/session";
import type { Admin } from "@/lib/types";
import type { ActionResult } from "./result";

type Session = {
  status: "authenticated";
  token: string;
  expiresAt: string;
  admin: Admin;
};
type LoginResponse =
  | Session
  | { status: "totp_required"; challengeToken: string }
  | { status: "totp_setup_required"; setupToken: string };

export type LoginStep = "done" | "totp" | "setup" | "password_change";

async function finish(session: Session): Promise<LoginStep> {
  await setSessionToken(session.token, session.expiresAt);
  await clearPending();
  return session.admin.mustChangePassword ? "password_change" : "done";
}

export async function loginAction(
  email: string,
  password: string,
): Promise<ActionResult<{ step: LoginStep }>> {
  try {
    const result = await apiSend<LoginResponse>(
      "/auth/login",
      "POST",
      { email, password },
      null,
    );
    if (result.status === "totp_required") {
      await setPending({ kind: "totp", token: result.challengeToken });
      return { ok: true, data: { step: "totp" } };
    }
    if (result.status === "totp_setup_required") {
      await setPending({ kind: "setup", token: result.setupToken });
      return { ok: true, data: { step: "setup" } };
    }
    return { ok: true, data: { step: await finish(result) } };
  } catch (error) {
    return { ok: false, error: errorMessage(error) };
  }
}

export async function verifyTotpAction(
  code: string,
): Promise<ActionResult<{ step: LoginStep }>> {
  const pending = await getPending();
  if (pending?.kind !== "totp") {
    return { ok: false, error: "Your sign-in expired. Start again." };
  }
  try {
    const session = await apiSend<Session>(
      "/auth/2fa/verify",
      "POST",
      { code },
      pending.token,
    );
    return { ok: true, data: { step: await finish(session) } };
  } catch (error) {
    return { ok: false, error: errorMessage(error) };
  }
}

export async function beginTotpSetupAction(): Promise<
  ActionResult<{ secret: string; qr: string }>
> {
  const pending = await getPending();
  if (pending?.kind !== "setup") {
    return { ok: false, error: "Your sign-in expired. Start again." };
  }
  try {
    const setup = await apiSend<{ secret: string; otpauthUri: string }>(
      "/auth/2fa/setup",
      "POST",
      {},
      pending.token,
    );
    const qr = await QRCode.toDataURL(setup.otpauthUri, { margin: 1, width: 220 });
    return { ok: true, data: { secret: setup.secret, qr } };
  } catch (error) {
    return { ok: false, error: errorMessage(error) };
  }
}

export async function enableTotpAction(
  code: string,
): Promise<ActionResult<{ step: LoginStep }>> {
  const pending = await getPending();
  if (pending?.kind !== "setup") {
    return { ok: false, error: "Your sign-in expired. Start again." };
  }
  try {
    const session = await apiSend<Session>(
      "/auth/2fa/enable",
      "POST",
      { code },
      pending.token,
    );
    return { ok: true, data: { step: await finish(session) } };
  } catch (error) {
    return { ok: false, error: errorMessage(error) };
  }
}

export async function cancelLoginAction() {
  await clearPending();
}

export async function logoutAction() {
  await clearSession();
  redirect("/login");
}

export async function changePasswordAction(
  currentPassword: string,
  newPassword: string,
): Promise<ActionResult> {
  try {
    const session = await apiSend<Session>("/auth/change-password", "POST", {
      currentPassword,
      newPassword,
    });
    await setSessionToken(session.token, session.expiresAt);
    return { ok: true };
  } catch (error) {
    return { ok: false, error: errorMessage(error) };
  }
}
