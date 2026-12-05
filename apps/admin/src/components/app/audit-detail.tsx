"use client";

import { Eye } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle, DialogTrigger } from "@/components/ui/dialog";
import { formatDateTime } from "@/lib/format";
import type { AuditRow } from "@/lib/types";

export function AuditDetail({ row }: { row: AuditRow }) {
  return (
    <Dialog>
      <DialogTrigger render={<Button variant="ghost" size="icon-sm" aria-label="View change details" />}>
        <Eye />
      </DialogTrigger>
      <DialogContent className="max-h-[90svh] overflow-y-auto sm:max-w-xl">
        <DialogHeader>
          <DialogTitle className="font-mono text-base">{row.action}</DialogTitle>
          <DialogDescription>
            {row.summary} · {formatDateTime(row.createdAt)}
          </DialogDescription>
        </DialogHeader>
        <dl className="grid gap-1 text-xs text-muted-foreground">
          <div>By: <span className="text-foreground">{row.adminEmail ?? "system"}</span></div>
          {row.resourceType && <div>Target: <span className="font-mono text-foreground">{row.resourceType} {row.resourceId}</span></div>}
          {row.ip && <div>IP: <span className="font-mono text-foreground">{row.ip}</span></div>}
        </dl>
        <div className="grid gap-3 sm:grid-cols-2">
          {(["before", "after"] as const).map((key) => (
            <div key={key}>
              <h3 className="mb-1 text-xs font-medium capitalize">{key}</h3>
              <pre className="max-h-64 overflow-auto rounded-lg bg-muted p-2.5 font-mono text-[11px] leading-relaxed">
                {row[key] ? JSON.stringify(row[key], null, 2) : "—"}
              </pre>
            </div>
          ))}
        </div>
      </DialogContent>
    </Dialog>
  );
}
