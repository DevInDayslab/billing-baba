import Link from "next/link";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { buttonVariants } from "@/components/ui/button";
import { cn } from "@/lib/utils";

/** Server-rendered pager: keeps the other query params and swaps `page`. */
export function Pager({
  basePath,
  params,
  page,
  totalPages,
  total,
}: {
  basePath: string;
  params: Record<string, string | undefined>;
  page: number;
  totalPages: number;
  total: number;
}) {
  const href = (p: number) => {
    const qs = new URLSearchParams();
    for (const [k, v] of Object.entries({ ...params, page: String(p) })) if (v) qs.set(k, v);
    return `${basePath}?${qs.toString()}`;
  };
  return (
    <div className="flex items-center justify-between px-1 pt-4 text-xs text-muted-foreground">
      <span>
        {total.toLocaleString("en-IN")} result{total === 1 ? "" : "s"}
        {totalPages > 1 && ` · page ${page} of ${totalPages}`}
      </span>
      {totalPages > 1 && (
        <div className="flex gap-2">
          <Link
            aria-disabled={page <= 1}
            href={href(Math.max(1, page - 1))}
            className={cn(buttonVariants({ variant: "outline", size: "sm" }), page <= 1 && "pointer-events-none opacity-40")}
          >
            <ChevronLeft /> Prev
          </Link>
          <Link
            aria-disabled={page >= totalPages}
            href={href(Math.min(totalPages, page + 1))}
            className={cn(buttonVariants({ variant: "outline", size: "sm" }), page >= totalPages && "pointer-events-none opacity-40")}
          >
            Next <ChevronRight />
          </Link>
        </div>
      )}
    </div>
  );
}
