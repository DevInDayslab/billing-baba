import { Info } from "lucide-react";
import type { AiPricing } from "@/lib/types";

/** Tells the reader exactly how the rupee estimate was produced. */
export function AiPricingNote({ pricing }: { pricing: AiPricing }) {
  return (
    <p className="flex gap-1.5 text-xs text-muted-foreground">
      <Info className="mt-0.5 size-3.5 shrink-0" />
      <span>
        Estimate, not a bill. Priced for <span className="font-mono">{pricing.model}</span> at ${pricing.inputUsdPerMTok}/M input and ${pricing.outputUsdPerMTok}/M output tokens, ₹{pricing.usdInr}/US$
        {pricing.source === "default" ? " (built-in list prices)" : pricing.source === "env" ? " (set by the server)" : " (model not in the price list, flash pricing assumed)"}.
        If some calls used the cheaper fallback model, the real cost is lower.
      </span>
    </p>
  );
}
