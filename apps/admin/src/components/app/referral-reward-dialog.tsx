"use client";

import { Pencil } from "lucide-react";
import { adjustReferralRewardAction } from "@/actions/admin-actions";
import { Field, FormDialog } from "@/components/app/form-dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Textarea } from "@/components/ui/textarea";

/** Grant, change or cancel one referral's reward (not once it is on the licence). */
export function ReferralRewardDialog({ referralId, days }: { referralId: string; days: number }) {
  return (
    <FormDialog
      trigger={
        <Button variant="ghost" size="sm" aria-label="Adjust reward">
          <Pencil /> Adjust
        </Button>
      }
      title="Adjust referral reward"
      description="Days are added to the referrer's licence now if it is active, otherwise kept for their next purchase. Enter 0 to cancel the reward."
      submitLabel="Save reward"
      successMessage="Reward updated"
      onSubmit={(f) => adjustReferralRewardAction(referralId, Number(f.get("days")), String(f.get("reason")))}
    >
      <Field label="Reward days" htmlFor="reward-days">
        <Input id="reward-days" name="days" type="number" min={0} max={365} defaultValue={days || 30} required />
      </Field>
      <Field label="Reason" htmlFor="reward-reason" hint="Recorded in the audit log.">
        <Textarea id="reward-reason" name="reason" required minLength={5} maxLength={500} rows={3} />
      </Field>
    </FormDialog>
  );
}
