"use client";

import { useTransition } from "react";
import { Power } from "lucide-react";
import { toast } from "sonner";
import { updateCouponAction } from "@/actions/admin-actions";
import { Button } from "@/components/ui/button";

export function CouponToggle({ id, isActive }: { id: string; isActive: boolean }) {
  const [pending, start] = useTransition();
  return (
    <Button
      variant={isActive ? "destructive" : "outline"}
      disabled={pending}
      onClick={() =>
        start(async () => {
          const res = await updateCouponAction(id, { isActive: !isActive });
          if (res.ok) toast.success(isActive ? "Coupon deactivated" : "Coupon activated");
          else toast.error(res.error);
        })
      }
    >
      <Power /> {isActive ? "Deactivate" : "Activate"}
    </Button>
  );
}
