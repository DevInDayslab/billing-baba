"use client";

import { Pencil, Plus } from "lucide-react";
import { createCouponAction, updateCouponAction, type CouponFormValues } from "@/actions/admin-actions";
import { Field, FormDialog } from "@/components/app/form-dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import type { Coupon, PlanOption } from "@/lib/types";
import { formatInr } from "@/lib/format";

/** ISO → value for <input type="datetime-local"> in the browser's zone. */
function toLocalInput(iso: string | null): string {
  if (!iso) return "";
  const d = new Date(iso);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}
const toIso = (value: FormDataEntryValue | null) => (value ? new Date(String(value)).toISOString() : null);
const toNumberOrNull = (value: FormDataEntryValue | null) => (value === null || value === "" ? null : Number(value));

export function CouponFormDialog({ coupon, plans }: { coupon?: Coupon; plans: PlanOption[] }) {
  const editing = !!coupon;

  function read(form: FormData): CouponFormValues {
    return {
      ...(editing ? {} : { code: String(form.get("code")) }),
      description: String(form.get("description") ?? "").trim() || null,
      discountPercent: Number(form.get("discountPercent")),
      maxDiscountAmount: toNumberOrNull(form.get("maxDiscountAmount")),
      validFrom: toIso(form.get("validFrom")),
      validTo: toIso(form.get("validTo")),
      usageLimit: toNumberOrNull(form.get("usageLimit")),
      perAccountLimit: toNumberOrNull(form.get("perAccountLimit")),
      applicablePlanIds: form.getAll("plan").map(String),
    };
  }

  return (
    <FormDialog
      trigger={
        editing ? (
          <Button variant="outline">
            <Pencil /> Edit
          </Button>
        ) : (
          <Button>
            <Plus /> New coupon
          </Button>
        )
      }
      title={editing ? `Edit ${coupon.code}` : "New coupon"}
      description="Percentage discount applied to the plan price at Razorpay checkout."
      submitLabel={editing ? "Save changes" : "Create coupon"}
      successMessage={editing ? "Coupon updated" : "Coupon created"}
      onSubmit={(form) => (editing ? updateCouponAction(coupon.id, read(form)) : createCouponAction(read(form)))}
    >
      {!editing && (
        <Field label="Code" htmlFor="code" hint="Letters, numbers, - and _. Not case sensitive.">
          <Input id="code" name="code" required minLength={3} maxLength={30} placeholder="DIWALI25" className="font-mono uppercase" />
        </Field>
      )}
      <Field label="Description" htmlFor="description" hint="Internal note, not shown to customers.">
        <Input id="description" name="description" maxLength={200} defaultValue={coupon?.description ?? ""} />
      </Field>
      <div className="grid grid-cols-2 gap-3">
        <Field label="Discount (%)" htmlFor="discountPercent">
          <Input id="discountPercent" name="discountPercent" type="number" step="0.01" min="0.01" max="99.99" required defaultValue={coupon?.discountPercent ?? ""} />
        </Field>
        <Field label="Max discount (₹)" htmlFor="maxDiscountAmount" hint="Optional cap.">
          <Input id="maxDiscountAmount" name="maxDiscountAmount" type="number" step="1" min="1" defaultValue={coupon?.maxDiscountAmount ?? ""} />
        </Field>
      </div>
      <div className="grid grid-cols-2 gap-3">
        <Field label="Valid from" htmlFor="validFrom">
          <Input id="validFrom" name="validFrom" type="datetime-local" defaultValue={toLocalInput(coupon?.validFrom ?? null)} />
        </Field>
        <Field label="Valid until" htmlFor="validTo">
          <Input id="validTo" name="validTo" type="datetime-local" defaultValue={toLocalInput(coupon?.validTo ?? null)} />
        </Field>
      </div>
      <div className="grid grid-cols-2 gap-3">
        <Field label="Total uses" htmlFor="usageLimit" hint="Empty = unlimited.">
          <Input id="usageLimit" name="usageLimit" type="number" min="1" defaultValue={coupon?.usageLimit ?? ""} />
        </Field>
        <Field label="Uses per account" htmlFor="perAccountLimit" hint="Empty = unlimited.">
          <Input id="perAccountLimit" name="perAccountLimit" type="number" min="1" defaultValue={editing ? (coupon.perAccountLimit ?? "") : 1} />
        </Field>
      </div>
      {plans.length > 0 && (
        <fieldset className="grid gap-2">
          <legend className="text-sm font-medium">Applies to</legend>
          <p className="text-xs text-muted-foreground">Leave all unticked to allow every plan.</p>
          <div className="grid gap-1.5 rounded-lg border p-2.5">
            {plans.map((plan) => (
              <label key={plan.id} className="flex items-center gap-2 text-sm">
                <input
                  type="checkbox"
                  name="plan"
                  value={plan.id}
                  defaultChecked={coupon?.applicablePlanIds.includes(plan.id)}
                  className="size-4 accent-[var(--brand)]"
                />
                {plan.name} · {plan.durationDays} days · {formatInr(plan.price)}
              </label>
            ))}
          </div>
        </fieldset>
      )}
    </FormDialog>
  );
}
