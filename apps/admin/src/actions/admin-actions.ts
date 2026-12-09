"use server";

import { revalidatePath } from "next/cache";
import { apiGet, apiSend, errorMessage } from "@/lib/api";
import type { ContactHistory, ReferralSettings, RenewalReminderSettings } from "@/lib/types";
import type { ActionResult } from "./result";

async function run<T = undefined>(
  paths: string[],
  fn: () => Promise<T>,
): Promise<ActionResult<T>> {
  try {
    const data = await fn();
    for (const path of paths) revalidatePath(path);
    return { ok: true, data };
  } catch (error) {
    return { ok: false, error: errorMessage(error) };
  }
}

// ---- Licences ------------------------------------------------------------

export async function activateLicenceAction(accountId: string, durationDays: number, reason: string) {
  return run([`/accounts/${accountId}`, "/licences"], () =>
    apiSend(`/accounts/${accountId}/licence/activate`, "POST", { durationDays, reason }),
  );
}
export async function extendLicenceAction(accountId: string, days: number, reason: string) {
  return run([`/accounts/${accountId}`, "/licences"], () =>
    apiSend(`/accounts/${accountId}/licence/extend`, "POST", { days, reason }),
  );
}
export async function revokeLicenceAction(accountId: string, reason: string) {
  return run([`/accounts/${accountId}`, "/licences"], () =>
    apiSend(`/accounts/${accountId}/licence/revoke`, "POST", { reason }),
  );
}

// ---- Coupons -------------------------------------------------------------

export type CouponFormValues = {
  code?: string;
  description: string | null;
  discountPercent: number;
  maxDiscountAmount: number | null;
  validFrom: string | null;
  validTo: string | null;
  usageLimit: number | null;
  perAccountLimit: number | null;
  applicablePlanIds: string[];
  isActive?: boolean;
};

export async function createCouponAction(values: CouponFormValues) {
  return run<{ id: string }>(["/coupons"], () => apiSend("/coupons", "POST", values));
}
export async function updateCouponAction(id: string, values: Partial<CouponFormValues>) {
  return run([`/coupons/${id}`, "/coupons"], () => apiSend(`/coupons/${id}`, "PATCH", values));
}

// ---- Admin users & roles -------------------------------------------------

export async function createAdminAction(values: { email: string; name: string; roleId: string; password: string; phone?: string | null; note?: string | null }) {
  return run(["/admins"], () => apiSend("/admins", "POST", values));
}
export async function updateAdminAction(id: string, values: { name?: string; roleId?: string; isActive?: boolean; phone?: string | null; note?: string | null }) {
  return run(["/admins"], () => apiSend(`/admins/${id}`, "PATCH", values));
}
export async function resetAdminPasswordAction(id: string, password: string) {
  return run(["/admins"], () => apiSend(`/admins/${id}/reset-password`, "POST", { password }));
}
export async function createRoleAction(values: { name: string; description?: string; permissions: string[] }) {
  return run(["/roles", "/admins"], () => apiSend("/roles", "POST", values));
}
export async function updateRoleAction(id: string, values: { name?: string; description?: string; permissions?: string[] }) {
  return run(["/roles", "/admins"], () => apiSend(`/roles/${id}`, "PATCH", values));
}

// ---- Renewal outreach ----------------------------------------------------

export type ContactFormValues = {
  channel: string;
  outcome: string;
  note: string | null;
  couponCode: string | null;
  followUpAt: string | null;
};

export async function logContactAction(accountId: string, values: ContactFormValues) {
  return run(["/licences", `/accounts/${accountId}`], () =>
    apiSend(`/accounts/${accountId}/contacts`, "POST", values),
  );
}

export async function getContactHistoryAction(accountId: string): Promise<ActionResult<ContactHistory>> {
  try {
    return { ok: true, data: await apiGet<ContactHistory>(`/accounts/${accountId}/contacts`) };
  } catch (error) {
    return { ok: false, error: errorMessage(error) };
  }
}

// ---- Staff hardening -----------------------------------------------------

export async function revokeAdminSessionsAction(id: string) {
  return run(["/admins"], () => apiSend(`/admins/${id}/revoke-sessions`, "POST", {}));
}

export async function deleteRoleAction(id: string) {
  return run(["/roles", "/admins"], () => apiSend(`/roles/${id}`, "DELETE"));
}

export async function sendRenewalReminderAction(accountId: string) {
  return run(["/licences", `/accounts/${accountId}`], () =>
    apiSend(`/accounts/${accountId}/renewal-reminder`, "POST", {}),
  );
}

// ---- Referrals -----------------------------------------------------------

export async function updateReferralSettingsAction(values: Partial<ReferralSettings>) {
  return run(["/referrals"], () => apiSend("/referrals/settings", "PATCH", values));
}
export async function adjustReferralRewardAction(referralId: string, days: number, reason: string) {
  return run(["/referrals"], () => apiSend(`/referrals/${referralId}/reward`, "POST", { days, reason }));
}

export async function updateRenewalReminderSettingsAction(values: Partial<RenewalReminderSettings>) {
  return run(["/licences"], () => apiSend("/outreach/reminder-settings", "PATCH", values));
}
