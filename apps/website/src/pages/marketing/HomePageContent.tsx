import { useLayoutEffect } from 'react';
import { useLocation } from 'react-router-dom';
import {
  Audience,
  ClosingCta,
  Faq,
  Features,
  Hero,
  OfflineSync,
  Platforms,
  ProblemSolution,
} from '../../components/landing/sections';

/** Home page body only — layout (skip link optional) is provided by MarketingLayout. */
export function HomePageContent() {
  const { hash } = useLocation();

  useLayoutEffect(() => {
    if (!hash || hash === '#') return;
    const id = hash.slice(1);
    const el = document.getElementById(id);
    if (el) el.scrollIntoView({ behavior: 'smooth' });
  }, [hash]);

  return (
    <>
      <a
        href="#main"
        className="sr-only focus:not-sr-only focus:fixed focus:left-4 focus:top-4 focus:z-50 focus:rounded-md focus:bg-primary focus:px-4 focus:py-2 focus:text-primary-foreground"
      >
        Skip to content
      </a>
      <main id="main">
        <div id="top" />
        <Hero />
        <ProblemSolution />
        <Features />
        <OfflineSync />
        <Platforms />
        <Audience />
        <Faq />
        <ClosingCta />
      </main>
    </>
  );
}
