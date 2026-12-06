import { NextResponse, type NextRequest } from "next/server";

const SESSION_COOKIE = "bb_admin";
const REFRESH_WITHIN_SECONDS = 10 * 60;
const PUBLIC_PATHS = new Set(["/login", "/forgot-password", "/reset-password"]);

function tokenExpiry(token: string): number | null {
  try {
    const payload = JSON.parse(
      atob(token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/")),
    ) as { exp?: number };
    return typeof payload.exp === "number" ? payload.exp : null;
  } catch {
    return null;
  }
}

/**
 * Optimistic gate only: the API re-checks every request. Also slides the
 * session forward: a token close to expiry is refreshed (the API caps total
 * session age at 8 hours).
 */
export async function proxy(request: NextRequest) {
  const { pathname } = request.nextUrl;
  if (PUBLIC_PATHS.has(pathname)) return NextResponse.next();

  const token = request.cookies.get(SESSION_COOKIE)?.value;
  const exp = token ? tokenExpiry(token) : null;
  const now = Math.floor(Date.now() / 1000);
  if (!token || exp === null || exp <= now) {
    const url = new URL("/login", request.url);
    const response = NextResponse.redirect(url);
    response.cookies.delete(SESSION_COOKIE);
    return response;
  }

  if (exp - now < REFRESH_WITHIN_SECONDS && process.env.ADMIN_API_BASE_URL) {
    try {
      const res = await fetch(
        `${process.env.ADMIN_API_BASE_URL.replace(/\/$/, "")}/admin/auth/refresh`,
        { method: "POST", headers: { authorization: `Bearer ${token}`, "content-type": "application/json" }, body: "{}" },
      );
      if (res.ok) {
        const { data } = (await res.json()) as { data: { token: string; expiresAt: string } };
        const headers = new Headers(request.headers);
        const others = request.cookies
          .getAll()
          .filter((c) => c.name !== SESSION_COOKIE)
          .map((c) => `${c.name}=${c.value}`);
        headers.set("cookie", [...others, `${SESSION_COOKIE}=${data.token}`].join("; "));
        const response = NextResponse.next({ request: { headers } });
        response.cookies.set(SESSION_COOKIE, data.token, {
          httpOnly: true,
          secure: process.env.NODE_ENV === "production",
          sameSite: "strict",
          path: "/",
          maxAge: Math.max(60, Math.floor((new Date(data.expiresAt).getTime() - Date.now()) / 1000)),
        });
        return response;
      }
      if (res.status === 401) {
        const response = NextResponse.redirect(new URL("/login?expired=1", request.url));
        response.cookies.delete(SESSION_COOKIE);
        return response;
      }
    } catch {
      // API unreachable: let the page render its own error state.
    }
  }
  return NextResponse.next();
}

export const config = {
  matcher: ["/((?!_next/static|_next/image|favicon.ico|.*\\.(?:png|jpg|jpeg|svg|webp|ico)$).*)"],
};
