export const CHANNELS = [
  { value: "call", label: "Phone call" },
  { value: "whatsapp", label: "WhatsApp" },
  { value: "sms", label: "SMS" },
  { value: "email", label: "Email" },
  { value: "visit", label: "In person" },
];

export const OUTCOMES = [
  { value: "no_answer", label: "No answer", tone: "neutral" },
  { value: "call_back", label: "Asked to call back", tone: "warning" },
  { value: "interested", label: "Interested", tone: "brand" },
  { value: "renewed", label: "Renewed", tone: "success" },
  { value: "not_interested", label: "Not interested", tone: "danger" },
  { value: "wrong_number", label: "Wrong number", tone: "danger" },
  { value: "other", label: "Other", tone: "neutral" },
] as const;

export const outcomeLabel = (v: string | null | undefined) =>
  OUTCOMES.find((o) => o.value === v)?.label ?? v ?? "—";
export const outcomeTone = (v: string | null | undefined): "neutral" | "warning" | "brand" | "success" | "danger" =>
  OUTCOMES.find((o) => o.value === v)?.tone ?? "neutral";
export const channelLabel = (v: string | null | undefined) =>
  CHANNELS.find((c) => c.value === v)?.label ?? v ?? "—";

/** Digits only, as wa.me expects. Assumes Indian numbers when no country code is stored. */
export function whatsappNumber(phone: string): string {
  const digits = phone.replace(/\D/g, "");
  return digits.length === 10 ? `91${digits}` : digits;
}

export function renewalMessage(input: {
  customerName: string | null;
  repName: string;
  expiresOn: string;
  daysLeft: number;
  coupon?: { code: string; discountPercent: number } | null;
}): string {
  const first = (input.customerName ?? "").trim().split(/\s+/)[0] || "there";
  const validity =
    input.daysLeft > 0
      ? `Your Billing Baba licence is valid until ${input.expiresOn} (${input.daysLeft} day${input.daysLeft === 1 ? "" : "s"} left).`
      : `Your Billing Baba licence expired on ${input.expiresOn}.`;
  const offer = input.coupon
    ? ` Renew now and get ${input.coupon.discountPercent}% off with code ${input.coupon.code}.`
    : " Renew now to keep billing without interruption.";
  return `Hi ${first}, this is ${input.repName} from Billing Baba. ${validity}${offer} Reply here and I'll help you renew.`;
}
