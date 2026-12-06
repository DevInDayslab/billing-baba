"use client";

import { Send } from "lucide-react";
import { sendRenewalReminderAction } from "@/actions/admin-actions";
import { FormDialog } from "@/components/app/form-dialog";
import { Button } from "@/components/ui/button";

/** Sends the approved WhatsApp renewal template; the API logs it as a contact. */
export function RenewalReminderButton({ accountId, name }: { accountId: string; name: string }) {
  return (
    <FormDialog
      trigger={
        <Button variant="outline" size="sm" aria-label={`Send renewal reminder to ${name}`}>
          <Send /> Remind
        </Button>
      }
      title="Send renewal reminder"
      description={`${name} gets the approved WhatsApp renewal message with their plan and expiry date.`}
      submitLabel="Send on WhatsApp"
      successMessage="Reminder sent"
      onSubmit={() => sendRenewalReminderAction(accountId)}
    >
      <p className="text-sm text-muted-foreground">
        It is recorded in the contact history. A second send on the same day is not delivered again.
      </p>
    </FormDialog>
  );
}
