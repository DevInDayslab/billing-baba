"use client";

import { useState, useTransition } from "react";
import { toast } from "sonner";
import { updateRenewalReminderSettingsAction } from "@/actions/admin-actions";
import { Field } from "@/components/app/form-dialog";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { NativeSelect } from "@/components/ui/native-select";
import type { RenewalReminderSettings } from "@/lib/types";

function parseDays(raw: string): number[] | null {
  const parts = raw.split(/[\s,]+/).filter(Boolean);
  const days = parts.map(Number);
  if (days.length === 0 || days.length > 6 || days.some((d) => !Number.isInteger(d) || d < 0 || d > 60)) return null;
  return [...new Set(days)].sort((a, b) => b - a);
}

const hourLabel = (h: number) => `${String(h).padStart(2, "0")}:00`;

/** Automatic WhatsApp renewal reminders: on/off, which days, earliest hour (India time). */
export function RenewalReminderSettingsForm({ settings, canManage }: { settings: RenewalReminderSettings; canManage: boolean }) {
  const [enabled, setEnabled] = useState(settings.enabled);
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();

  function submit(form: FormData) {
    setError(null);
    const daysBefore = parseDays(String(form.get("daysBefore") ?? ""));
    if (!daysBefore) return setError("Enter up to 6 whole numbers between 0 and 60, separated by commas.");
    start(async () => {
      const res = await updateRenewalReminderSettingsAction({
        enabled,
        daysBefore,
        sendFromHour: Number(form.get("sendFromHour")),
      });
      if (!res.ok) return setError(res.error);
      toast.success(enabled ? "Automatic reminders saved" : "Automatic reminders turned off");
    });
  }

  return (
    <form action={submit} className="flex flex-wrap items-end gap-x-6 gap-y-4">
      {error && (
        <Alert variant="destructive" role="alert" className="w-full">
          <AlertDescription>{error}</AlertDescription>
        </Alert>
      )}
      <div className="flex w-full items-center gap-2">
        <Checkbox id="reminders-on" checked={enabled} onCheckedChange={(v) => setEnabled(Boolean(v))} disabled={!canManage} />
        <Label htmlFor="reminders-on">Send automatically</Label>
      </div>
      <div className="w-full max-w-xs"><Field label="Days before expiry" htmlFor="daysBefore" hint="Comma separated, e.g. 7, 3, 1. 0 = on the expiry day.">
        <Input id="daysBefore" name="daysBefore" defaultValue={settings.daysBefore.join(", ")} required disabled={!canManage} />
      </Field></div>
      <Field label="Send from (India time)" htmlFor="sendFromHour">
        <NativeSelect id="sendFromHour" name="sendFromHour" defaultValue={String(settings.sendFromHour)} disabled={!canManage}>
          {Array.from({ length: 23 }, (_, h) => (
            <option key={h} value={h}>{hourLabel(h)}</option>
          ))}
        </NativeSelect>
      </Field>
      {canManage && (
        <div className="w-full"><Button type="submit" disabled={pending}>{pending ? "Saving…" : "Save"}</Button></div>
      )}
    </form>
  );
}
