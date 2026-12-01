import { NextResponse, type NextRequest } from "next/server";
import { apiRaw } from "@/lib/api";

/**
 * CSV download. The browser holds no API token, so this route forwards the
 * request with the session cookie's token. The API checks the permission and
 * records the export in the audit log.
 */
export async function GET(request: NextRequest) {
  const sp = request.nextUrl.searchParams;
  const upstream = await apiRaw("/licences/expiring.csv", {
    window: sp.get("window"),
    days: sp.get("days"),
    q: sp.get("q"),
    contact: sp.get("contact"),
    assigned: sp.get("assigned"),
  });
  if (!upstream.ok) {
    const status = upstream.status === 401 ? 401 : upstream.status === 403 ? 403 : 502;
    return NextResponse.json({ error: "Export failed" }, { status });
  }
  return new NextResponse(upstream.body, {
    headers: {
      "content-type": "text/csv; charset=utf-8",
      "content-disposition": upstream.headers.get("content-disposition") ?? 'attachment; filename="licences.csv"',
      "cache-control": "no-store",
    },
  });
}
