import {
  Audience,
  ClosingCta,
  Faq,
  Features,
  Hero,
  OfflineSync,
  Platforms,
  ProblemSolution,
  SiteFooter,
} from '../../components/landing/sections';
import { SiteHeader } from '../../components/landing/SiteHeader';

export function LandingPage() {
  return (
    <>
      <a
        href="#main"
        className="sr-only focus:not-sr-only focus:fixed focus:left-4 focus:top-4 focus:z-50 focus:rounded-md focus:bg-primary focus:px-4 focus:py-2 focus:text-primary-foreground"
      >
        Skip to content
      </a>
      <SiteHeader />
      <main id="main">
        <Hero />
        <ProblemSolution />
        <Features />
        <OfflineSync />
        <Platforms />
        <Audience />
        <Faq />
        <ClosingCta />
      </main>
      <SiteFooter />
    </>
  );
}
