"use server";

import { redirect } from "next/navigation";
import { apiSend, errorMessage } from "@/lib/api";
import { clearSession, setSessionToken } from "@/lib/session";
import type { Admin } from "@/lib/types";
import type { ActionResult } from "./result";

type Session = {
  status: "authenticated";
  token: string;
  expiresAt: string;
  admin: Admin;
};
export type LoginStep = "done" | "password_change";

async function finish(session: Session): Promise<LoginStep> {
  await setSessionToken(session.token, session.expiresAt);
  return session.admin.mustChangePassword ? "password_change" : "done";
}

export async function loginAction(
  email: string,
  password: string,
): Promise<ActionResult<{ step: LoginStep }>> {
  try {
    const result = await apiSend<Session>(
      "/auth/login",
      "POST",
      { email, password },
      null,
    );
    return { ok: true, data: { step: await finish(result) } };
  } catch (error) {
    return { ok: false, error: errorMessage(error) };
  }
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

export async function forgotPasswordAction(email: string): Promise<ActionResult> {
  try {
    await apiSend("/auth/forgot-password", "POST", { email }, null);
    return { ok: true };
  } catch (error) {
    return { ok: false, error: errorMessage(error) };
  }
}

export async function resetPasswordAction(token: string, password: string): Promise<ActionResult> {
  try {
    await apiSend("/auth/reset-password", "POST", { token, password }, null);
    return { ok: true };
  } catch (error) {
    return { ok: false, error: errorMessage(error) };
  }
}
