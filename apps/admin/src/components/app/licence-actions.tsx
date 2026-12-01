"use client";

import { CalendarPlus, KeyRound, Ban } from "lucide-react";
import { activateLicenceAction, extendLicenceAction, revokeLicenceAction } from "@/actions/admin-actions";
import { Field, FormDialog } from "@/components/app/form-dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Textarea } from "@/components/ui/textarea";

const reasonField = (
  <Field label="Reason" htmlFor="reason" hint="Recorded in the audit log and on the customer’s licence history.">
    <Textarea id="reason" name="reason" required minLength={5} maxLength={500} rows={3} placeholder="e.g. Goodwill extension after payment issue" />
  </Field>
);

export function LicenceActions({
  accountId,
  licensed,
  canActivate,
  canExtend,
  canRevoke,
}: {
  accountId: string;
  licensed: boolean;
  canActivate: boolean;
  canExtend: boolean;
  canRevoke: boolean;
}) {
  return (
    <div className="flex flex-wrap gap-2">
      {!licensed && canActivate && (
        <FormDialog
          trigger={<Button><KeyRound /> Activate licence</Button>}
          title="Activate licence"
          description="Grants a Billing Baba Pro licence without a payment."
          submitLabel="Activate"
          successMessage="Licence activated"
          onSubmit={(f) => activateLicenceAction(accountId, Number(f.get("days")), String(f.get("reason")))}
        >
          <Field label="Duration (days)" htmlFor="days">
            <Input id="days" name="days" type="number" min={1} max={3650} defaultValue={30} required />
          </Field>
          {reasonField}
        </FormDialog>
      )}
      {licensed && canExtend && (
        <FormDialog
          trigger={<Button variant="outline"><CalendarPlus /> Extend</Button>}
          title="Extend licence"
          description="Adds days after the current expiry date."
          submitLabel="Extend"
          successMessage="Licence extended"
          onSubmit={(f) => extendLicenceAction(accountId, Number(f.get("days")), String(f.get("reason")))}
        >
          <Field label="Days to add" htmlFor="ext-days">
            <Input id="ext-days" name="days" type="number" min={1} max={3650} defaultValue={30} required />
          </Field>
          {reasonField}
        </FormDialog>
      )}
      {licensed && canRevoke && (
        <FormDialog
          trigger={<Button variant="destructive"><Ban /> Revoke</Button>}
          title="Revoke licence"
          description="Ends the licence immediately. The customer drops back to the free plan."
          submitLabel="Revoke licence"
          destructive
          successMessage="Licence revoked"
          onSubmit={(f) => revokeLicenceAction(accountId, String(f.get("reason")))}
        >
          {reasonField}
        </FormDialog>
      )}
    </div>
  );
}
