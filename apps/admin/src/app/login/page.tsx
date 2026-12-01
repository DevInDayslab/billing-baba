import type { Metadata } from "next";
import { LoginForm } from "./login-form";
import { BrandMark } from "@/components/brand";

export const metadata: Metadata = { title: "Sign in" };

export default async function LoginPage({
  searchParams,
}: {
  searchParams: Promise<{ expired?: string }>;
}) {
  const { expired } = await searchParams;
  return (
    <main className="canvas-glow grid min-h-svh place-items-center px-4 py-10">
      <div className="w-full max-w-sm">
        <div className="mb-8 flex flex-col items-center gap-3 text-center">
          <BrandMark className="size-11 rounded-2xl text-lg" />
          <div>
            <h1 className="text-xl font-semibold tracking-tight">Billing Baba Admin</h1>
            <p className="mt-1 text-sm text-muted-foreground">
              Sign in to manage licences, coupons and accounts.
            </p>
          </div>
        </div>
        <LoginForm expired={expired === "1"} />
        <p className="mt-6 text-center text-xs text-muted-foreground">
          Authorised staff only. All activity is recorded.
        </p>
      </div>
    </main>
  );
}
