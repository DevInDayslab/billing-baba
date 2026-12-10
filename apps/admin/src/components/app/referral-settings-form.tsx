"use client";

import { useState, useTransition } from "react";
import { toast } from "sonner";
import { updateReferralSettingsAction } from "@/actions/admin-actions";
import { Field } from "@/components/app/form-dialog";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import type { ReferralSettings } from "@/lib/types";

export function ReferralSettingsForm({ settings, canManage }: { settings: ReferralSettings; canManage: boolean }) {
  const [enabled, setEnabled] = useState(settings.enabled);
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();

  function submit(form: FormData) {
    setError(null);
    const cap = String(form.get("cap") ?? "").trim();
    start(async () => {
      const res = await updateReferralSettingsAction({
        enabled,
        rewardDays: Number(form.get("rewardDays")),
        applyWindowDays: Number(form.get("window")),
        maxTotalRewardDays: cap === "" ? null : Number(cap),
      });
      if (!res.ok) return setError(res.error);
      toast.success("Referral settings saved");
    });
  }

  return (
    <form action={submit} className="grid gap-4">
      {error && (
        <Alert variant="destructive" role="alert">
          <AlertDescription>{error}</AlertDescription>
        </Alert>
      )}
      <div className="flex items-center gap-2">
        <Checkbox id="enabled" checked={enabled} onCheckedChange={(v) => setEnabled(Boolean(v))} disabled={!canManage} />
        <Label htmlFor="enabled">Referral programme is on</Label>
      </div>
      <Field label="Reward days per paid referral" htmlFor="rewardDays">
        <Input id="rewardDays" name="rewardDays" type="number" min={1} max={365} defaultValue={settings.rewardDays} required disabled={!canManage} />
      </Field>
      <Field label="Max reward days per referrer per year" htmlFor="cap" hint="Up to 60 (two 30-day referrals a year). Leave empty for 60.">
        <Input id="cap" name="cap" type="number" min={1} max={60} defaultValue={settings.maxTotalRewardDays ?? ""} disabled={!canManage} />
      </Field>
      <Field label="Days after sign-up to enter a code" htmlFor="window">
        <Input id="window" name="window" type="number" min={1} max={365} defaultValue={settings.applyWindowDays} required disabled={!canManage} />
      </Field>
      {canManage && (
        <div><Button type="submit" disabled={pending}>{pending ? "Saving…" : "Save settings"}</Button></div>
      )}
    </form>
  );
}
