import "server-only";
import { headers } from "next/headers";
import { getSessionToken } from "@/lib/session";
import type { Paginated } from "@/lib/types";

/** Root of the Billing Baba API, e.g. http://localhost:3000/api/v1 */
function baseUrl() {
  const url = process.env.ADMIN_API_BASE_URL;
  if (!url) throw new Error("ADMIN_API_BASE_URL is not set");
  return url.replace(/\/$/, "");
}

export class ApiError extends Error {
  constructor(
    public status: number,
    public code: string,
    message: string,
    public details?: Record<string, string[]>,
  ) {
    super(message);
  }
}

type Options = {
  method?: "GET" | "POST" | "PATCH" | "DELETE";
  body?: unknown;
  query?: Record<string, string | number | undefined | null>;
  /** Override the cookie session (login / 2FA steps use short-lived tokens). */
  token?: string | null;
};

async function request(path: string, options: Options = {}) {
  const token =
    options.token === undefined ? await getSessionToken() : options.token;
  const incoming = await headers();
  const url = new URL(`${baseUrl()}/admin${path}`);
  for (const [key, value] of Object.entries(options.query ?? {})) {
    if (value !== undefined && value !== null && value !== "") {
      url.searchParams.set(key, String(value));
    }
  }

  let response: Response;
  try {
    response = await fetch(url, {
      method: options.method ?? "GET",
      cache: "no-store",
      headers: {
        "content-type": "application/json",
        ...(token ? { authorization: `Bearer ${token}` } : {}),
        // Lets the API audit log record the real client address.
        ...(incoming.get("x-forwarded-for")
          ? { "x-forwarded-for": incoming.get("x-forwarded-for") as string }
          : {}),
        "user-agent": incoming.get("user-agent") ?? "billing-baba-admin",
      },
      body: options.body === undefined ? undefined : JSON.stringify(options.body),
    });
  } catch {
    throw new ApiError(0, "NETWORK", "Could not reach the Billing Baba API.");
  }

  const json = (await response.json().catch(() => null)) as
    | { data?: unknown; meta?: unknown; error?: { code: string; message: string; details?: Record<string, string[]> } }
    | null;
  if (!response.ok) {
    throw new ApiError(
      response.status,
      json?.error?.code ?? "ERROR",
      json?.error?.message ?? `Request failed (${response.status})`,
      json?.error?.details,
    );
  }
  return json;
}

export async function apiGet<T>(path: string, query?: Options["query"]): Promise<T> {
  return (await request(path, { query }))?.data as T;
}

export async function apiList<T>(path: string, query?: Options["query"]): Promise<Paginated<T>> {
  return (await request(path, { query })) as unknown as Paginated<T>;
}

export async function apiSend<T>(
  path: string,
  method: "POST" | "PATCH" | "DELETE",
  body?: unknown,
  token?: string | null,
): Promise<T> {
  return (await request(path, { method, body: body ?? {}, token }))?.data as T;
}

export function errorMessage(error: unknown): string {
  if (error instanceof ApiError) {
    const first = error.details && Object.values(error.details)[0]?.[0];
    return first ? `${error.message} ${first}` : error.message;
  }
  return "Something went wrong. Please try again.";
}

/** Public plan catalogue (no auth): used to pick which plans a coupon applies to. */
export async function getPlanOptions(): Promise<import("@/lib/types").PlanOption[]> {
  try {
    const res = await fetch(`${baseUrl()}/subscription/plans`, { cache: "no-store" });
    if (!res.ok) return [];
    const json = (await res.json()) as {
      data: { id: string; name: string; durationDays: number; price: string }[];
    };
    return json.data.map((p) => ({
      id: p.id,
      name: p.name,
      durationDays: p.durationDays,
      price: p.price,
    }));
  } catch {
    return [];
  }
}

/** Raw authenticated GET (CSV download): returns the upstream response untouched. */
export async function apiRaw(path: string, query?: Options["query"]): Promise<Response> {
  const token = await getSessionToken();
  const url = new URL(`${baseUrl()}/admin${path}`);
  for (const [k, v] of Object.entries(query ?? {})) {
    if (v !== undefined && v !== null && v !== "") url.searchParams.set(k, String(v));
  }
  return fetch(url, {
    cache: "no-store",
    headers: token ? { authorization: `Bearer ${token}` } : {},
  });
}
