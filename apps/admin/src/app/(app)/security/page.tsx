import type { Metadata } from "next";
import { ChangePasswordForm } from "@/components/app/change-password-form";
import { Pill } from "@/components/app/badges";
import { PageHeader } from "@/components/app/page-header";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { requireAdmin } from "@/lib/auth";

export const metadata: Metadata = { title: "Password & 2FA" };

export default async function SecurityPage() {
  const admin = await requireAdmin();
  return (
    <>
      <PageHeader title="Password & two-factor" description="Protect your admin account." />
      <div className="grid gap-4 lg:grid-cols-2">
        <Card>
          <CardHeader>
            <CardTitle>Change password</CardTitle>
            <CardDescription>You will stay signed in on this device; other sessions end.</CardDescription>
          </CardHeader>
          <CardContent>
            <ChangePasswordForm forced={admin.mustChangePassword} />
          </CardContent>
        </Card>
        <Card>
          <CardHeader>
            <CardTitle>Two-factor authentication</CardTitle>
            <CardDescription>Required at every sign-in.</CardDescription>
          </CardHeader>
          <CardContent className="grid gap-3 text-sm">
            <div className="flex items-center justify-between">
              <span className="text-muted-foreground">Status</span>
              {admin.totpEnabled ? <Pill tone="success">Enabled</Pill> : <Pill tone="warning">Not set up</Pill>}
            </div>
            <p className="text-muted-foreground">
              Lost your phone? Ask a super admin to reset two-factor for your account; you will enrol a new authenticator at next sign-in.
            </p>
          </CardContent>
        </Card>
      </div>
    </>
  );
}
