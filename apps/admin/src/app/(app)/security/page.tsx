import type { Metadata } from "next";
import { ChangePasswordForm } from "@/components/app/change-password-form";
import { PageHeader } from "@/components/app/page-header";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { requireAdmin } from "@/lib/auth";

export const metadata: Metadata = { title: "Password" };

export default async function SecurityPage() {
  const admin = await requireAdmin();
  return (
    <>
      <PageHeader title="Password" description="Protect your admin account." />
      <div className="grid max-w-xl gap-4">
        <Card>
          <CardHeader>
            <CardTitle>Change password</CardTitle>
            <CardDescription>You will stay signed in on this device; other sessions end.</CardDescription>
          </CardHeader>
          <CardContent>
            <ChangePasswordForm forced={admin.mustChangePassword} />
          </CardContent>
        </Card>
      </div>
    </>
  );
}
