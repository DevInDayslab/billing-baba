"use client";

import { useMemo, useState } from "react";
import { Check, Info } from "lucide-react";
import type { PermissionInfo } from "@/lib/types";
import { cn } from "@/lib/utils";

function groupOf(permissions: PermissionInfo[]) {
  const groups = new Map<string, PermissionInfo[]>();
  for (const p of permissions) groups.set(p.group, [...(groups.get(p.group) ?? []), p]);
  return [...groups.entries()];
}

/**
 * Checkbox list that explains each permission: what it allows, what it does
 * not, and what it depends on. Ticking one also ticks what it requires.
 * Renders real checkboxes named "permission", so it works inside a <form>.
 */
export function PermissionPicker({
  permissions,
  defaultSelected = [],
}: {
  permissions: PermissionInfo[];
  defaultSelected?: string[];
}) {
  const [selected, setSelected] = useState<Set<string>>(new Set(defaultSelected));
  const byKey = useMemo(() => new Map(permissions.map((p) => [p.key, p])), [permissions]);

  function toggle(key: string) {
    const next = new Set(selected);
    if (next.has(key)) {
      next.delete(key);
      // Anything that depends on this one no longer makes sense.
      for (const p of permissions) if (p.requires?.includes(key)) next.delete(p.key);
    } else {
      next.add(key);
      for (const dep of byKey.get(key)?.requires ?? []) next.add(dep);
    }
    setSelected(next);
  }

  function preset(keys: string[]) {
    setSelected(new Set(keys));
  }
  const viewOnly = permissions.filter((p) => p.key.endsWith(".view")).map((p) => p.key);

  return (
    <div className="grid gap-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <p className="text-xs text-muted-foreground">
          {selected.size} of {permissions.length} permissions selected
        </p>
        <div className="flex gap-1.5 text-xs">
          <button type="button" className="rounded-full border px-2.5 py-1 hover:bg-muted" onClick={() => preset(viewOnly)}>
            View-only
          </button>
          <button type="button" className="rounded-full border px-2.5 py-1 hover:bg-muted" onClick={() => preset(permissions.map((p) => p.key))}>
            Everything
          </button>
          <button type="button" className="rounded-full border px-2.5 py-1 hover:bg-muted" onClick={() => preset([])}>
            Clear
          </button>
        </div>
      </div>

      {groupOf(permissions).map(([group, items]) => (
        <section key={group} className="rounded-xl border">
          <h3 className="border-b bg-muted/40 px-3 py-2 text-xs font-semibold tracking-wide uppercase text-muted-foreground">
            {group}
          </h3>
          <ul className="divide-y">
            {items.map((p) => {
              const on = selected.has(p.key);
              return (
                <li key={p.key}>
                  <label className={cn("flex cursor-pointer gap-3 px-3 py-3 transition-colors hover:bg-muted/30", on && "bg-accent/40")}>
                    <input
                      type="checkbox"
                      name="permission"
                      value={p.key}
                      checked={on}
                      onChange={() => toggle(p.key)}
                      className="mt-1 size-4 shrink-0 accent-[var(--brand)]"
                    />
                    <span className="grid min-w-0 gap-1.5">
                      <span className="flex flex-wrap items-baseline gap-2">
                        <span className="text-sm font-medium">{p.label}</span>
                        <code className="font-mono text-[11px] text-muted-foreground">{p.key}</code>
                      </span>
                      <ul className="grid gap-0.5 text-xs text-foreground/80">
                        {p.grants.map((g) => (
                          <li key={g} className="flex gap-1.5">
                            <Check className="mt-0.5 size-3 shrink-0 text-success" />
                            {g}
                          </li>
                        ))}
                      </ul>
                      <span className="flex gap-1.5 text-xs text-muted-foreground">
                        <Info className="mt-0.5 size-3 shrink-0" />
                        <span>
                          {p.limits}
                          {p.requires?.length ? ` Needs: ${p.requires.map((r) => byKey.get(r)?.label ?? r).join(", ")}.` : ""}
                        </span>
                      </span>
                    </span>
                  </label>
                </li>
              );
            })}
          </ul>
        </section>
      ))}
    </div>
  );
}
