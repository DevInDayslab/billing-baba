"use client";

import { useEffect, useRef, useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { ShieldCheck } from "lucide-react";
import {
  beginTotpSetupAction,
  cancelLoginAction,
  enableTotpAction,
  loginAction,
  verifyTotpAction,
  type LoginStep,
} from "@/actions/auth";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Card, CardContent } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";

type Step = "credentials" | "totp" | "setup";

export function LoginForm({ expired }: { expired: boolean }) {
  const router = useRouter();
  const [step, setStep] = useState<Step>("credentials");
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();
  const [setup, setSetup] = useState<{ secret: string; qr: string } | null>(null);
  const setupRequested = useRef(false);

  function proceed(next: LoginStep) {
    if (next === "done") router.replace("/");
    else if (next === "password_change") router.replace("/security");
    else setStep(next);
  }

  useEffect(() => {
    if (step !== "setup" || setupRequested.current) return;
    setupRequested.current = true;
    beginTotpSetupAction().then((res) => {
      if (res.ok && res.data) setSetup(res.data);
      else if (!res.ok) setError(res.error);
    });
  }, [step]);

  function submitCredentials(form: FormData) {
    setError(null);
    start(async () => {
      const res = await loginAction(String(form.get("email")), String(form.get("password")));
      if (!res.ok) return setError(res.error);
      if (res.data) proceed(res.data.step);
    });
  }

  function submitCode(form: FormData) {
    setError(null);
    const code = String(form.get("code")).replace(/\s/g, "");
    start(async () => {
      const res = await (step === "setup" ? enableTotpAction(code) : verifyTotpAction(code));
      if (!res.ok) return setError(res.error);
      if (res.data) proceed(res.data.step);
    });
  }

  function back() {
    setupRequested.current = false;
    setSetup(null);
    setError(null);
    setStep("credentials");
    void cancelLoginAction();
  }

  return (
    <Card className="border-border/80 bg-card/80 backdrop-blur">
      <CardContent className="pt-6">
        {expired && step === "credentials" && (
          <Alert className="mb-4">
            <AlertDescription>Your session ended. Please sign in again.</AlertDescription>
          </Alert>
        )}
        {error && (
          <Alert variant="destructive" className="mb-4" role="alert">
            <AlertDescription>{error}</AlertDescription>
          </Alert>
        )}

        {step === "credentials" && (
          <form action={submitCredentials} className="grid gap-4">
            <div className="grid gap-1.5">
              <Label htmlFor="email">Email</Label>
              <Input id="email" name="email" type="email" autoComplete="username" required autoFocus />
            </div>
            <div className="grid gap-1.5">
              <Label htmlFor="password">Password</Label>
              <Input id="password" name="password" type="password" autoComplete="current-password" required />
            </div>
            <Button type="submit" size="lg" disabled={pending}>
              {pending ? "Signing in…" : "Continue"}
            </Button>
          </form>
        )}

        {(step === "totp" || step === "setup") && (
          <form action={submitCode} className="grid gap-4">
            <div className="flex items-start gap-3">
              <span className="grid size-9 shrink-0 place-items-center rounded-lg bg-accent text-accent-foreground">
                <ShieldCheck className="size-4" />
              </span>
              <div>
                <h2 className="text-sm font-medium">
                  {step === "setup" ? "Set up two-factor sign-in" : "Two-factor code"}
                </h2>
                <p className="mt-0.5 text-xs text-muted-foreground">
                  {step === "setup"
                    ? "Scan this QR code with an authenticator app, then enter the 6-digit code."
                    : "Enter the 6-digit code from your authenticator app."}
                </p>
              </div>
            </div>

            {step === "setup" && (
              <div className="grid justify-items-center gap-2 rounded-lg border bg-background/60 p-3">
                {setup ? (
                  <>
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img src={setup.qr} alt="Authenticator QR code" className="size-44 rounded bg-white p-1" />
                    <p className="text-center text-[11px] text-muted-foreground">
                      Can’t scan? Enter this key manually:
                    </p>
                    <code className="break-all text-center font-mono text-xs">{setup.secret}</code>
                  </>
                ) : (
                  <p className="py-10 text-xs text-muted-foreground">Preparing your key…</p>
                )}
              </div>
            )}

            <div className="grid gap-1.5">
              <Label htmlFor="code">Authentication code</Label>
              <Input
                id="code"
                name="code"
                inputMode="numeric"
                autoComplete="one-time-code"
                pattern="[0-9 ]{6,7}"
                maxLength={7}
                placeholder="123456"
                className="text-center font-mono text-lg tracking-[0.4em]"
                required
                autoFocus
              />
            </div>
            <Button type="submit" size="lg" disabled={pending || (step === "setup" && !setup)}>
              {pending ? "Verifying…" : step === "setup" ? "Enable and sign in" : "Verify"}
            </Button>
            <Button type="button" variant="ghost" size="sm" onClick={back}>
              Use a different account
            </Button>
          </form>
        )}
      </CardContent>
    </Card>
  );
}
