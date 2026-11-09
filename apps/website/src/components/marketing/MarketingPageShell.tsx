import type { ReactNode } from 'react';

type MarketingPageShellProps = {
  /** Short label above the title */
  eyebrow?: string;
  title: ReactNode;
  lede?: ReactNode;
  children: ReactNode;
  /** Extra main landmark id for skip links */
  mainId?: string;
};

export function MarketingPageShell({
  eyebrow,
  title,
  lede,
  children,
  mainId = 'marketing-main',
}: MarketingPageShellProps) {
  return (
    <div className="min-h-[calc(100vh-4rem)] bg-background">
      <header className="border-b border-border bg-paper-deep">
        <div className="container-page py-12 lg:py-16">
          {eyebrow ? <p className="text-eyebrow text-primary">{eyebrow}</p> : null}
          <h1 className="text-h2 mt-4 text-foreground">{title}</h1>
          {lede ? <p className="text-lede mt-5 max-w-2xl text-muted-foreground">{lede}</p> : null}
        </div>
      </header>
      <main id={mainId} className="container-page pb-16 pt-10 lg:pb-24 lg:pt-12">
        {children}
      </main>
    </div>
  );
}
