import { useEffect, useState } from "react";
import { Menu, X } from "lucide-react";

import { Button } from "@/components/ui/button";
import { cn } from "@/lib/utils";
import { Logo } from "./Logo";

const NAV = [
  { href: "#features", label: "Features" },
  { href: "#sync", label: "Offline & sync" },
  { href: "#download", label: "Platforms" },
  { href: "#who", label: "Who it’s for" },
  { href: "#faq", label: "FAQ" },
  { href: "#pricing", label: "Pricing" },
];

/** Highlights the nav item for the section currently in view. */
function useActiveSection(ids: string[]) {
  const [active, setActive] = useState<string | null>(null);
  useEffect(() => {
    const els = ids.map((id) => document.getElementById(id)).filter(Boolean) as HTMLElement[];
    if (!els.length) return;
    const io = new IntersectionObserver(
      (entries) => {
        for (const e of entries) if (e.isIntersecting) setActive(e.target.id);
      },
      { rootMargin: "-45% 0px -50% 0px" },
    );
    els.forEach((el) => io.observe(el));
    return () => io.disconnect();
  }, [ids]);
  return active;
}

const IDS = NAV.map((n) => n.href.slice(1));

export function SiteHeader() {
  const [open, setOpen] = useState(false);
  const active = useActiveSection(IDS);

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => e.key === "Escape" && setOpen(false);
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open]);

  return (
    <header className="sticky top-0 z-40 border-b border-border/80 bg-background/92 backdrop-blur-md">
      <div className="container-page flex h-16 items-center justify-between gap-6">
        <a href="#top" aria-label="Billing Baba home" className="shrink-0">
          <Logo />
        </a>

        <nav aria-label="Main" className="hidden lg:block">
          <ul className="flex items-center gap-1 text-sm">
            {NAV.map((item) => {
              const isActive = active === item.href.slice(1);
              return (
                <li key={item.href}>
                  <a
                    href={item.href}
                    aria-current={isActive ? "true" : undefined}
                    className={cn(
                      "relative rounded-md px-3 py-2 transition-colors duration-200 hover:bg-muted hover:text-foreground",
                      isActive ? "text-foreground" : "text-muted-foreground",
                    )}
                  >
                    {item.label}
                    <span
                      aria-hidden="true"
                      className={cn(
                        "absolute inset-x-3 -bottom-[13px] h-0.5 rounded-full bg-primary transition-transform duration-200",
                        isActive ? "scale-x-100" : "scale-x-0",
                      )}
                    />
                  </a>
                </li>
              );
            })}
          </ul>
        </nav>

        <div className="flex items-center gap-2">
          <a
            href="#contact"
            className="hidden px-3 text-sm text-muted-foreground transition-colors duration-200 hover:text-foreground xl:inline"
          >
            Contact sales
          </a>
          <Button asChild className="hidden sm:inline-flex">
            <a href="#download">Get Billing Baba</a>
          </Button>
          <Button asChild className="h-10 sm:hidden">
            <a href="#download">Get the app</a>
          </Button>
          <Button
            variant="ghost"
            size="icon"
            className="size-11 lg:hidden"
            aria-expanded={open}
            aria-controls="mobile-nav"
            aria-label={open ? "Close menu" : "Open menu"}
            onClick={() => setOpen((v) => !v)}
          >
            {open ? <X /> : <Menu />}
          </Button>
        </div>
      </div>

      {open && (
        <nav id="mobile-nav" aria-label="Mobile" className="border-t border-border bg-background lg:hidden">
          <ul className="container-page flex flex-col py-3">
            {NAV.map((item) => (
              <li key={item.href}>
                <a
                  href={item.href}
                  onClick={() => setOpen(false)}
                  className="flex h-12 items-center border-b border-border/70 text-base text-foreground"
                >
                  {item.label}
                </a>
              </li>
            ))}
            <li className="flex flex-col gap-2 pt-4 pb-2">
              <Button asChild size="xl">
                <a href="#download" onClick={() => setOpen(false)}>
                  Get Billing Baba
                </a>
              </Button>
              <Button asChild size="xl" variant="quiet">
                <a href="#contact" onClick={() => setOpen(false)}>
                  Contact sales
                </a>
              </Button>
            </li>
          </ul>
        </nav>
      )}
    </header>
  );
}
