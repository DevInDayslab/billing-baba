"use client";

import { useEffect, useState, useTransition } from "react";
import { Copy, MessageCircle, Phone, PhoneCall } from "lucide-react";
import { toast } from "sonner";
import {
  assignAccountsAction,
  getContactHistoryAction,
  logContactAction,
} from "@/actions/admin-actions";
import { Pill } from "@/components/app/badges";
import { Field } from "@/components/app/form-dialog";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import { Textarea } from "@/components/ui/textarea";
import { formatDate, formatDateTime } from "@/lib/format";
import {
  CHANNELS,
  OUTCOMES,
  channelLabel,
  outcomeLabel,
  outcomeTone,
  renewalMessage,
  whatsappNumber,
} from "@/lib/outreach";
import type { Assignee, ContactHistory, ExpiringRow, OfferCoupon } from "@/lib/types";

/** Everything a rep needs for one customer: call, message with a coupon, log the outcome, see history. */
export function RenewalContactDialog({
  lead,
  repName,
  coupons,
  assignees,
  canLog,
  canAssign,
}: {
  lead: ExpiringRow;
  repName: string;
  coupons: OfferCoupon[];
  assignees: Assignee[];
  canLog: boolean;
  canAssign: boolean;
}) {
  const [open, setOpen] = useState(false);
  const [history, setHistory] = useState<ContactHistory | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [couponCode, setCouponCode] = useState("");
  const [pending, start] = useTransition();
  const [assignee, setAssignee] = useState(lead.assignedToId ?? "");

  const coupon = coupons.find((c) => c.code === couponCode) ?? null;
  const message = renewalMessage({
    customerName: lead.name,
    repName,
    expiresOn: formatDate(lead.planExpiresAt),
    daysLeft: lead.daysLeft,
    coupon,
  });
  const waUrl = `https://wa.me/${whatsappNumber(lead.phone)}?text=${encodeURIComponent(message)}`;

  useEffect(() => {
    if (!open) return;
    let alive = true;
    getContactHistoryAction(lead.id).then((res) => {
      if (!alive) return;
      if (res.ok && res.data) {
        setHistory(res.data);
        setAssignee(res.data.assignedToId ?? "");
      }
    });
    return () => {
      alive = false;
    };
  }, [open, lead.id]);

  function submit(form: FormData) {
    setError(null);
    const follow = String(form.get("followUp") ?? "");
    start(async () => {
      const res = await logContactAction(lead.id, {
        channel: String(form.get("channel")),
        outcome: String(form.get("outcome")),
        note: String(form.get("note") ?? "").trim() || null,
        couponCode: couponCode || null,
        followUpAt: follow ? new Date(`${follow}T09:00:00`).toISOString() : null,
      });
      if (!res.ok) return setError(res.error);
      toast.success("Contact logged");
      setOpen(false);
    });
  }

  function saveAssignment(value: string) {
    setAssignee(value);
    start(async () => {
      const res = await assignAccountsAction([lead.id], value || null);
      if (res.ok) toast.success(value ? "Assigned" : "Unassigned");
      else toast.error(res.error);
    });
  }

  const tomorrow = new Date(Date.now() + 86400000).toISOString().slice(0, 10);

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger render={<Button size="sm" variant={lead.contactCount ? "outline" : "default"} />}>
        <PhoneCall /> Contact
      </DialogTrigger>
      <DialogContent className="max-h-[92svh] overflow-y-auto sm:max-w-3xl">
        <DialogHeader>
          <DialogTitle>{lead.name || "Unnamed customer"}</DialogTitle>
          <DialogDescription>
            {lead.phone}
            {lead.email ? ` · ${lead.email}` : ""} · licence {lead.daysLeft > 0 ? `ends ${formatDate(lead.planExpiresAt)} (${lead.daysLeft}d left)` : `expired ${formatDate(lead.planExpiresAt)}`}
          </DialogDescription>
        </DialogHeader>

        <div className="grid gap-4 md:grid-cols-2">
          <div className="grid content-start gap-4">
            <section className="grid gap-2 rounded-xl border p-3">
              <h3 className="text-sm font-medium">1. Reach out</h3>
              <div className="flex flex-wrap gap-2">
                <a href={`tel:${lead.phone}`} className="inline-flex h-8 items-center gap-1.5 rounded-lg border px-2.5 text-sm hover:bg-muted">
                  <Phone className="size-4" /> Call
                </a>
                <a href={waUrl} target="_blank" rel="noopener noreferrer" className="inline-flex h-8 items-center gap-1.5 rounded-lg border px-2.5 text-sm hover:bg-muted">
                  <MessageCircle className="size-4" /> WhatsApp
                </a>
                <Button type="button" variant="outline" size="sm" onClick={() => { void navigator.clipboard.writeText(lead.phone); toast.success("Number copied"); }}>
                  <Copy /> Number
                </Button>
              </div>
              <Field label="Offer a coupon (optional)" htmlFor="offer">
                <NativeSelect id="offer" className="w-full" value={couponCode} onChange={(e) => setCouponCode(e.target.value)}>
                  <option value="">No coupon</option>
                  {coupons.map((c) => (
                    <option key={c.code} value={c.code}>
                      {c.code} · {c.discountPercent}% off{c.validTo ? ` · until ${formatDate(c.validTo)}` : ""}
                    </option>
                  ))}
                </NativeSelect>
              </Field>
              <div className="grid gap-1.5">
                <span className="text-sm font-medium">Message</span>
                <p className="rounded-lg bg-muted/60 p-2.5 text-xs leading-relaxed">{message}</p>
                <Button type="button" variant="outline" size="sm" className="w-fit" onClick={() => { void navigator.clipboard.writeText(message); toast.success("Message copied"); }}>
                  <Copy /> Copy message
                </Button>
              </div>
            </section>

            {canAssign && (
              <section className="grid gap-2 rounded-xl border p-3">
                <h3 className="text-sm font-medium">Owner</h3>
                <NativeSelect className="w-full" aria-label="Assigned to" value={assignee} onChange={(e) => saveAssignment(e.target.value)} disabled={pending}>
                  <option value="">Unassigned</option>
                  {assignees.map((a) => (
                    <option key={a.id} value={a.id}>{a.name} · {a.role}</option>
                  ))}
                </NativeSelect>
              </section>
            )}
          </div>

          <div className="grid content-start gap-4">
            {canLog && (
              <form action={submit} className="grid gap-3 rounded-xl border p-3">
                <h3 className="text-sm font-medium">2. Log what happened</h3>
                {error && (
                  <Alert variant="destructive" role="alert">
                    <AlertDescription>{error}</AlertDescription>
                  </Alert>
                )}
                <div className="grid gap-3 sm:grid-cols-2">
                  <Field label="How" htmlFor="channel">
                    <NativeSelect id="channel" name="channel" className="w-full" defaultValue="call">
                      {CHANNELS.map((c) => (<option key={c.value} value={c.value}>{c.label}</option>))}
                    </NativeSelect>
                  </Field>
                  <Field label="Outcome" htmlFor="outcome">
                    <NativeSelect id="outcome" name="outcome" className="w-full" defaultValue="no_answer">
                      {OUTCOMES.map((o) => (<option key={o.value} value={o.value}>{o.label}</option>))}
                    </NativeSelect>
                  </Field>
                </div>
                <Field label="Note" htmlFor="note">
                  <Textarea id="note" name="note" rows={3} maxLength={1000} placeholder="What did they say? Any objection?" />
                </Field>
                <Field label="Follow up on" htmlFor="followUp" hint={couponCode ? `Logged with coupon ${couponCode}.` : "Optional. Shows as due in the list."}>
                  <Input id="followUp" name="followUp" type="date" min={tomorrow} />
                </Field>
                <Button type="submit" disabled={pending}>{pending ? "Saving…" : "Save contact"}</Button>
              </form>
            )}

            <section className="grid gap-2 rounded-xl border p-3">
              <h3 className="text-sm font-medium">History</h3>
              {!history ? (
                <p className="text-xs text-muted-foreground">Loading…</p>
              ) : history.contacts.length === 0 ? (
                <p className="text-xs text-muted-foreground">Nobody has contacted this customer yet.</p>
              ) : (
                <ol className="grid max-h-60 gap-3 overflow-y-auto pr-1">
                  {history.contacts.map((c) => (
                    <li key={c.id} className="text-xs">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <Pill tone={outcomeTone(c.outcome)}>{outcomeLabel(c.outcome)}</Pill>
                        <span className="text-muted-foreground">{channelLabel(c.channel)} · {c.adminName ?? "Staff"} · {formatDateTime(c.createdAt)}</span>
                      </div>
                      {c.note && <p className="mt-1">{c.note}</p>}
                      {(c.couponCode || c.followUpAt) && (
                        <p className="mt-0.5 text-muted-foreground">
                          {c.couponCode ? `Offered ${c.couponCode}. ` : ""}
                          {c.followUpAt ? `Follow up ${formatDate(c.followUpAt)}.` : ""}
                        </p>
                      )}
                    </li>
                  ))}
                </ol>
              )}
            </section>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
