import { AppSidebar } from "@/components/app/app-sidebar";
import { SidebarInset, SidebarProvider, SidebarTrigger } from "@/components/ui/sidebar";
import { Separator } from "@/components/ui/separator";
import { ThemeToggle } from "@/components/app/theme-toggle";
import { requireAdmin } from "@/lib/auth";

export default async function AppLayout({ children }: { children: React.ReactNode }) {
  const admin = await requireAdmin();
  return (
    <SidebarProvider>
      <AppSidebar admin={admin} />
      <SidebarInset className="canvas-glow">
        <header className="flex h-14 items-center gap-2 px-4">
          <SidebarTrigger className="-ml-1" />
          <Separator orientation="vertical" className="mx-1 h-4" />
          <span className="text-xs text-muted-foreground">
            Signed in as {admin.email}
          </span>
          <div className="ml-auto">
            <ThemeToggle />
          </div>
        </header>
        <div className="mx-auto w-full min-w-0 max-w-6xl flex-1 px-4 pb-10 md:px-6">{children}</div>
      </SidebarInset>
    </SidebarProvider>
  );
}
