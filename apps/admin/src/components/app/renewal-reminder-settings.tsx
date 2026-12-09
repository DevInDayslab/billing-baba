"use client";

import { useState, useTransition } from "react";
import { toast } from "sonner";
import { updateRenewalReminderSettingsAction } from "@/actions/admin-actions";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Label } from "@/components/ui/label";
import { NativeSelect } from "@/components/ui/native-select";
import { Switch } from "@/components/ui/switch";
import type { RenewalReminderSettings } from "@/lib/types";
import { cn } from "@/lib/utils";

/** Day choices shown as chips; any saved value outside this list is kept and shown too. */
const DAY_CHOICES = [30, 15, 7, 3, 1, 0];

const dayLabel = (d: number) => (d === 0 ? "On expiry day" : d === 1 ? "1 day before" : `${d} days before`);

function hourLabel(h: number) {
  const suffix = h < 12 ? "AM" : "PM";
  const twelve = h % 12 === 0 ? 12 : h % 12;
  return `${twelve}:00 ${suffix}`;
}

function summary(days: number[], hour: number) {
  const before = days.filter((d) => d > 0);
  const join = (xs: string[]) => (xs.length > 1 ? `${xs.slice(0, -1).join(", ")} and ${xs.at(-1)}` : xs[0]);
  const parts: string[] = [];
  if (before.length) parts.push(`${join(before.map(String))} ${before.length === 1 && before[0] === 1 ? "day" : "days"} before their plan ends`);
  if (days.includes(0)) parts.push("on the day it ends");
  return `Customers get a WhatsApp reminder ${parts.join(" and ")}, sent after ${hourLabel(hour)} India time.`;
}

/** Automatic WhatsApp renewal reminders: on/off, which days, earliest hour (India time). */
export function RenewalReminderSettingsForm({ settings, canManage }: { settings: RenewalReminderSettings; canManage: boolean }) {
  const [saved, setSaved] = useState(settings);
  const [enabled, setEnabled] = useState(settings.enabled);
  const [days, setDays] = useState<number[]>(settings.daysBefore);
  const [hour, setHour] = useState(settings.sendFromHour);
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();

  const choices = [...new Set([...DAY_CHOICES, ...saved.daysBefore])].sort((a, b) => b - a);
  const sorted = [...days].sort((a, b) => b - a);
  const dirty =
    enabled !== saved.enabled || hour !== saved.sendFromHour || sorted.join() !== [...saved.daysBefore].sort((a, b) => b - a).join();

  function toggleDay(d: number) {
    setDays((cur) => (cur.includes(d) ? cur.filter((x) => x !== d) : [...cur, d]));
  }

  function save(next: { enabled: boolean; daysBefore: number[]; sendFromHour: number }) {
    setError(null);
    if (next.daysBefore.length === 0) return setError("Pick at least one day.");
    start(async () => {
      const res = await updateRenewalReminderSettingsAction(next);
      if (!res.ok) return setError(res.error);
      setSaved(next);
      toast.success(next.enabled ? "Automatic reminders are on" : "Automatic reminders are off");
    });
  }

  return (
    <div className="grid gap-5">
      {error && (
        <Alert variant="destructive" role="alert">
          <AlertDescription>{error}</AlertDescription>
        </Alert>
      )}

      <div className="flex items-start justify-between gap-4 rounded-lg border p-4">
        <div className="grid gap-1">
          <Label htmlFor="reminders-on" className="text-base">
            {enabled ? "Automatic reminders are on" : "Automatic reminders are off"}
          </Label>
          <p className="text-sm text-muted-foreground">
            {enabled ? summary(sorted, hour) : "Turn on to remind customers on WhatsApp before their plan ends."}
          </p>
        </div>
        <Switch
          id="reminders-on"
          checked={enabled}
          disabled={!canManage || pending}
          onCheckedChange={(v) => setEnabled(Boolean(v))}
          aria-label="Send automatic reminders"
        />
      </div>

      <div className={cn("grid gap-5", !enabled && "opacity-50")}>
        <div className="grid gap-2">
          <span className="text-sm font-medium">When to remind</span>
          <div className="flex flex-wrap gap-2" role="group" aria-label="Days before the plan ends">
            {choices.map((d) => {
              const on = days.includes(d);
              return (
                <button
                  key={d}
                  type="button"
                  aria-pressed={on}
                  disabled={!canManage || !enabled}
                  onClick={() => toggleDay(d)}
                  className={cn(
                    "rounded-full border px-3 py-1.5 text-sm transition-colors disabled:cursor-not-allowed",
                    on ? "border-primary bg-primary text-primary-foreground" : "text-muted-foreground hover:text-foreground",
                  )}
                >
                  {dayLabel(d)}
                </button>
              );
            })}
          </div>
        </div>

        <div className="grid max-w-56 gap-2">
          <Label htmlFor="sendFromHour">Send after</Label>
          <NativeSelect
            id="sendFromHour"
            value={String(hour)}
            onChange={(e) => setHour(Number(e.target.value))}
            disabled={!canManage || !enabled}
          >
            {[...new Set([...Array.from({ length: 15 }, (_, i) => i + 7), saved.sendFromHour])].sort((a, b) => a - b).map((h) => (
              <option key={h} value={h}>{hourLabel(h)} (India time)</option>
            ))}
          </NativeSelect>
        </div>
      </div>

      {canManage && dirty && (
        <div className="flex gap-2">
          <Button onClick={() => save({ enabled, daysBefore: sorted, sendFromHour: hour })} disabled={pending}>
            {pending ? "Saving…" : "Save changes"}
          </Button>
          <Button
            variant="ghost"
            disabled={pending}
            onClick={() => {
              setEnabled(saved.enabled);
              setDays(saved.daysBefore);
              setHour(saved.sendFromHour);
              setError(null);
            }}
          >
            Cancel
          </Button>
        </div>
      )}
      {!canManage && <p className="text-xs text-muted-foreground">You can view these settings but not change them.</p>}
    </div>
  );
}
