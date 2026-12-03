"use client";

import { useState, useTransition } from "react";
import { toast } from "sonner";
import type { ActionResult } from "@/actions/result";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from "@/components/ui/dialog";
import { cn } from "@/lib/utils";

/**
 * Dialog with a form and a server action behind it. `onSubmit` returns the
 * action result; the dialog closes and toasts on success, shows the API's
 * message inline on failure.
 */
export function FormDialog({
  trigger,
  title,
  description,
  submitLabel,
  destructive,
  successMessage,
  onSubmit,
  children,
  className,
  onOpenChange,
}: {
  trigger: React.ReactElement;
  title: string;
  description?: string;
  submitLabel: string;
  destructive?: boolean;
  successMessage: string;
  onSubmit: (form: FormData) => Promise<ActionResult<unknown>>;
  children: React.ReactNode;
  className?: string;
  onOpenChange?: (open: boolean) => void;
}) {
  const [open, setOpen] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();

  function handleOpen(next: boolean) {
    setOpen(next);
    if (!next) setError(null);
    onOpenChange?.(next);
  }

  function submit(form: FormData) {
    setError(null);
    start(async () => {
      const result = await onSubmit(form);
      if (result.ok) {
        toast.success(successMessage);
        handleOpen(false);
      } else {
        setError(result.error);
      }
    });
  }

  return (
    <Dialog open={open} onOpenChange={handleOpen}>
      <DialogTrigger render={trigger} />
      <DialogContent className={cn("max-h-[90svh] overflow-y-auto sm:max-w-md", className)}>
        <form action={submit} className="grid gap-4">
          <DialogHeader>
            <DialogTitle>{title}</DialogTitle>
            {description && <DialogDescription>{description}</DialogDescription>}
          </DialogHeader>
          {error && (
            <Alert variant="destructive" role="alert">
              <AlertDescription>{error}</AlertDescription>
            </Alert>
          )}
          <div className="grid gap-3">{children}</div>
          <DialogFooter>
            <Button type="submit" variant={destructive ? "destructive" : "default"} disabled={pending}>
              {pending ? "Working…" : submitLabel}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}

export function Field({
  label,
  htmlFor,
  hint,
  children,
}: {
  label: string;
  htmlFor: string;
  hint?: string;
  children: React.ReactNode;
}) {
  return (
    <div className="grid content-start gap-1.5">
      <label htmlFor={htmlFor} className="text-sm font-medium">
        {label}
      </label>
      {children}
      {hint && <p className="text-xs text-muted-foreground">{hint}</p>}
    </div>
  );
}
