import "server-only";
import { redirect } from "next/navigation";
import { ApiError } from "@/lib/api";

export type Loaded<T> = { ok: true; data: T } | { ok: false; status: number; message: string };

/**
 * Runs a page's data loading and turns API failures into UI states:
 * 401 → sign in again, forced password change → /security, 403/other → inline message.
 */
export async function load<T>(fn: () => Promise<T>): Promise<Loaded<T>> {
  try {
    return { ok: true, data: await fn() };
  } catch (error) {
    if (error instanceof ApiError) {
      if (error.status === 401) redirect("/login?expired=1");
      if (error.code === "PASSWORD_CHANGE_REQUIRED") redirect("/security");
      return { ok: false, status: error.status, message: error.message };
    }
    throw error;
  }
}
