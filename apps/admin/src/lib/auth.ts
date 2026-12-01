import "server-only";
import { cache } from "react";
import { redirect } from "next/navigation";
import { ApiError, apiGet } from "@/lib/api";
import type { Admin } from "@/lib/types";

/** Current admin, or a redirect to /login. Deduplicated per request. */
export const requireAdmin = cache(async (): Promise<Admin> => {
  try {
    return await apiGet<Admin>("/auth/me");
  } catch (error) {
    if (error instanceof ApiError && error.status === 401) {
      redirect("/login?expired=1");
    }
    throw error;
  }
});

export function can(admin: Admin, permission: string) {
  return admin.permissions.includes(permission);
}
