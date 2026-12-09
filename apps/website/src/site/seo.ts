/**
 * Central SEO model. One route table drives:
 *  - runtime <head> updates (useSeo)
 *  - build-time static HTML, sitemap and OG images (scripts/generate-seo.ts, scripts/generate-og.ts)
 *
 * Keep this file free of browser-only imports so it runs under Node.
 */
import {
  FAQS,
  FEATURES,
  INDUSTRIES,
  INDUSTRY_DETAIL,
  PLATFORMS,
  PRICING,
  PRICING_FAQS,
  SITE,
  finalPrice,
  type Faq,
} from './data';
import { LEGAL, LEGAL_DOCS } from './legal';

export const ORIGIN = SITE.url.replace(/\/$/, '');
export const OG_WIDTH = 1200;
export const OG_HEIGHT = 630;

export type OgSpec = {
  /** File name (without extension) under /og/ */
  key: string;
  kicker: string;
  headline: string;
  /** Accent tone for the generated card */
  tone: 'violet' | 'amber' | 'green' | 'red' | 'blue' | 'ink' | 'pink' | 'teal';
};

export type SeoRoute = {
  path: string;
  title: string;
  description: string;
  og: OgSpec;
  /** Visible H1 (used in the static fallback body). */
  h1: string;
  noindex?: boolean;
  priority: number;
  changefreq: 'daily' | 'weekly' | 'monthly' | 'yearly';
  breadcrumbs?: { name: string; path: string }[];
  faq?: Faq[];
  /** Which structured-data flavour to add beyond WebPage/Breadcrumb/FAQ. */
  schema?: 'software' | 'platform-software' | 'about' | 'contact';
  platformId?: string;
  /** Extra static content for crawlers (rendered inside <noscript>). */
  sections?: { heading: string; items: { text: string; path?: string }[] }[];
};

/** Trim to a meta-description length, preferring a clean sentence end. */
const clip = (text: string, max = 158) => {
  const t = text.replace(/\s+/g, ' ').trim();
  if (t.length <= max) return t;
  const head = t.slice(0, max);
  const sentence = Math.max(head.lastIndexOf('. '), head.lastIndexOf('! '), head.lastIndexOf('? '));
  if (sentence >= 80) return head.slice(0, sentence + 1);
  const cut = t.slice(0, max - 1);
  return `${cut.slice(0, cut.lastIndexOf(' '))}…`;
};

const TONE_BY_FEATURE: Record<string, OgSpec['tone']> = {
  pos: 'violet',
  invoicing: 'amber',
  inventory: 'green',
  parties: 'red',
  'gst-reports': 'blue',
  'offline-sync': 'ink',
  reports: 'amber',
  'smart-pricing': 'pink',
  team: 'teal',
  banking: 'blue',
  'whatsapp-ai': 'green',
};

const TONE_BY_PLATFORM: Record<string, OgSpec['tone']> = {
  windows: 'blue',
  macos: 'violet',
  android: 'green',
  ios: 'amber',
};

const crumb = (name: string, path: string) => ({ name, path });
const HOME = crumb('Home', '/');

function buildRoutes(): SeoRoute[] {
  const routes: SeoRoute[] = [];

  routes.push({
    path: '/',
    title: 'Billing Baba: Offline-First GST Billing & POS Software for India',
    description:
      'Offline-first GST billing, POS and inventory software for Indian stores. Bill with no internet, track udhaar and sync to the cloud. On Windows, Mac, Android and iOS.',
    og: { key: 'home', kicker: 'Offline-first GST billing', headline: 'The billing app that never goes offline.', tone: 'violet' },
    h1: 'The billing app that never goes offline.',
    priority: 1,
    changefreq: 'weekly',
    schema: 'software',
    faq: FAQS,
    sections: [
      { heading: 'Features', items: FEATURES.map((f) => ({ text: `${f.title}: ${f.summary}`, path: `/features/${f.slug}` })) },
      { heading: 'Who it is for', items: INDUSTRIES.map((i) => ({ text: `${i.name}: ${i.headline}`, path: `/for/${i.slug}` })) },
      { heading: 'Download', items: PLATFORMS.map((p) => ({ text: `${p.name}: ${p.requirement}`, path: `/download/${p.slug}` })) },
    ],
  });

  routes.push({
    path: '/features',
    title: 'Features: POS, GST Invoicing, Inventory & Reports | Billing Baba',
    description:
      'Explore Billing Baba: counter POS, GST invoicing, inventory, udhaar ledgers, GST reports, smart pricing, team tasks and offline-first cloud sync in one app.',
    og: { key: 'features', kicker: 'Features', headline: 'Everything the counter needs.', tone: 'violet' },
    h1: 'Everything the counter needs. Nothing it doesn’t.',
    priority: 0.9,
    changefreq: 'monthly',
    breadcrumbs: [HOME, crumb('Features', '/features')],
    sections: [{ heading: 'All features', items: FEATURES.map((f) => ({ text: `${f.title}: ${f.summary}`, path: `/features/${f.slug}` })) }],
  });

  for (const f of FEATURES) {
    routes.push({
      path: `/features/${f.slug}`,
      title: f.soon ? `${f.title} (Coming Soon) | Billing Baba` : `${f.title} for Indian Businesses | Billing Baba`,
      description: clip(`${f.summary} ${f.lede}`),
      og: { key: `feature-${f.slug}`, kicker: f.kicker, headline: f.headline, tone: TONE_BY_FEATURE[f.slug] ?? 'violet' },
      h1: f.headline,
      priority: 0.8,
      changefreq: 'monthly',
      breadcrumbs: [HOME, crumb('Features', '/features'), crumb(f.title, `/features/${f.slug}`)],
      sections: [{ heading: `${f.title} in detail`, items: f.points.map((p) => ({ text: `${p.title}: ${p.body}` })) }],
    });
  }

  for (const i of INDUSTRIES) {
    routes.push({
      path: `/for/${i.slug}`,
      title: `Billing Software for ${i.name} | Billing Baba`,
      description: clip(i.lede),
      og: { key: `for-${i.slug}`, kicker: i.name, headline: i.headline, tone: 'violet' },
      h1: i.headline,
      priority: 0.7,
      changefreq: 'monthly',
      breadcrumbs: [HOME, crumb(i.name, `/for/${i.slug}`)],
      faq: INDUSTRY_DETAIL[i.slug]?.faqs,
      sections: [
        { heading: 'Common headaches, solved', items: i.pains.map((p) => ({ text: `${p.title}: ${p.body}` })) },
        ...(INDUSTRY_DETAIL[i.slug]
          ? [{ heading: INDUSTRY_DETAIL[i.slug].story.title, items: INDUSTRY_DETAIL[i.slug].story.body.map((x) => ({ text: x })) }]
          : []),
      ],
    });
  }

  routes.push({
    path: '/pricing',
    title: 'Pricing: Plans from ₹750 a Month | Billing Baba',
    description:
      'Simple Billing Baba plans by duration: ₹1,000 for 1 month, up to 25% off on the 12-month plan at ₹9,000 (₹750 a month). Offline-first GST billing, POS and inventory.',
    og: { key: 'pricing', kicker: 'Pricing', headline: 'Pay for the time you need. Save on longer.', tone: 'amber' },
    h1: 'Pay for the time you need. Save on longer.',
    priority: 0.9,
    changefreq: 'monthly',
    schema: 'software',
    breadcrumbs: [HOME, crumb('Pricing', '/pricing')],
    faq: PRICING_FAQS,
  });

  routes.push({
    path: '/compare',
    title: 'Billing Baba vs Cloud-Only Billing Apps & Paper Khata',
    description:
      'See how offline-first billing compares with cloud-only software and a paper khata: offline billing, GST invoices, sync, tier pricing and return-ready reports.',
    og: { key: 'compare', kicker: 'Compare', headline: 'Why stores pick offline-first.', tone: 'ink' },
    h1: 'Why stores pick offline-first.',
    priority: 0.6,
    changefreq: 'monthly',
    breadcrumbs: [HOME, crumb('Compare', '/compare')],
  });

  routes.push({
    path: '/download',
    title: 'Download Billing Baba for Windows, Mac, Android & iPhone',
    description:
      'Download Billing Baba on every device. Offline-first GST billing, POS and inventory for Windows, macOS, Android and iOS, with one account that syncs everywhere.',
    og: { key: 'download', kicker: 'Download', headline: 'Get Billing Baba on every device.', tone: 'blue' },
    h1: 'Get Billing Baba on every device.',
    priority: 0.9,
    changefreq: 'weekly',
    schema: 'software',
    breadcrumbs: [HOME, crumb('Download', '/download')],
    faq: FAQS.slice(0, 6),
    sections: [{ heading: 'Choose your platform', items: PLATFORMS.map((p) => ({ text: `${p.name}: ${p.requirement}`, path: `/download/${p.slug}` })) }],
  });

  for (const p of PLATFORMS) {
    routes.push({
      path: `/download/${p.slug}`,
      title: `Download Billing Baba for ${p.name} | Offline GST Billing`,
      description: clip(`${p.blurb} ${p.requirement}.`),
      og: { key: `download-${p.slug}`, kicker: `${p.kind} app`, headline: `Billing Baba for ${p.name}.`, tone: TONE_BY_PLATFORM[p.id] ?? 'violet' },
      h1: `Billing Baba for ${p.name}.`,
      priority: 0.8,
      changefreq: 'weekly',
      schema: 'platform-software',
      platformId: p.id,
      breadcrumbs: [HOME, crumb('Download', '/download'), crumb(p.name, `/download/${p.slug}`)],
      sections: [{ heading: 'Install guide', items: p.steps.map((s) => ({ text: s })) }],
    });
  }

  routes.push({
    path: '/changelog',
    title: 'What’s New: Release Notes | Billing Baba',
    description: 'Release notes and the latest builds of Billing Baba for Windows, Mac, Android and iOS.',
    og: { key: 'changelog', kicker: 'Changelog', headline: 'What’s new in Billing Baba.', tone: 'violet' },
    h1: 'What’s new.',
    priority: 0.4,
    changefreq: 'weekly',
    breadcrumbs: [HOME, crumb('What’s new', '/changelog')],
  });

  routes.push({
    path: '/about',
    title: 'About Billing Baba | Software for the Indian Counter',
    description:
      'Billing Baba is offline-first billing, POS and inventory software for Indian businesses, powered by DevInDays. Built for places where the internet comes and goes.',
    og: { key: 'about', kicker: 'About', headline: 'Software for the Indian counter.', tone: 'ink' },
    h1: 'Software for the Indian counter.',
    priority: 0.5,
    changefreq: 'yearly',
    schema: 'about',
    breadcrumbs: [HOME, crumb('About', '/about')],
  });

  routes.push({
    path: '/support',
    title: 'Support & Help Centre | Billing Baba',
    description:
      'Get help with Billing Baba: installation, offline billing and sync, GST invoices and reports. Email support@billingbaba.com and a real person will reply.',
    og: { key: 'support', kicker: 'Support', headline: 'We’ve got your back.', tone: 'green' },
    h1: 'We’ve got your back.',
    priority: 0.6,
    changefreq: 'monthly',
    breadcrumbs: [HOME, crumb('Support', '/support')],
    faq: FAQS,
  });

  routes.push({
    path: '/contact',
    title: 'Contact Billing Baba | Support & Sales',
    description:
      'Contact the Billing Baba team. Email support@billingbaba.com for help or hello@billingbaba.com for sales, multi-counter setups and partnerships.',
    og: { key: 'contact', kicker: 'Contact', headline: 'Talk to a human.', tone: 'violet' },
    h1: 'Talk to a human.',
    priority: 0.6,
    changefreq: 'yearly',
    schema: 'contact',
    breadcrumbs: [HOME, crumb('Contact', '/contact')],
  });

  routes.push({
    path: '/legal',
    title: 'Legal: Terms, Privacy, Refunds and Policies | Billing Baba',
    description:
      'All Billing Baba legal documents in one place: Terms of Use, Privacy Policy, Refund and Cancellation, Cookie Policy, Acceptable Use and Grievance Redressal.',
    og: { key: 'default', kicker: 'Legal', headline: 'Policies and terms.', tone: 'ink' },
    h1: 'Policies and terms.',
    priority: 0.3,
    changefreq: 'yearly',
    breadcrumbs: [HOME, crumb('Legal', '/legal')],
    sections: [{ heading: 'Documents', items: LEGAL_DOCS.map((d) => ({ text: `${d.title}: ${d.short}`, path: d.path })) }],
  });

  for (const d of LEGAL_DOCS) {
    routes.push({
      path: d.path,
      title: `${d.title} | Billing Baba`,
      description: clip(d.description),
      og: { key: 'default', kicker: 'Legal', headline: `${d.title}.`, tone: 'ink' },
      h1: d.title,
      priority: 0.3,
      changefreq: 'yearly',
      breadcrumbs: [HOME, crumb('Legal', '/legal'), crumb(d.title, d.path)],
      sections: [
        { heading: 'In short', items: d.summary.map((t) => ({ text: t })) },
        { heading: 'Contents', items: d.sections.map((x) => ({ text: x.title })) },
      ],
    });
  }

  // Utility routes: reachable, but not for search.
  for (const path of ['/reset-password', '/verify-email']) {
    routes.push({
      path,
      title: 'Account | Billing Baba',
      description: 'Billing Baba account help.',
      og: { key: 'default', kicker: 'Billing Baba', headline: 'Offline-first GST billing.', tone: 'violet' },
      h1: 'Account',
      noindex: true,
      priority: 0,
      changefreq: 'yearly',
    });
  }

  return routes;
}

export const ROUTES: SeoRoute[] = buildRoutes();

export const DEFAULT_OG: OgSpec = {
  key: 'default',
  kicker: 'Billing Baba',
  headline: 'Offline-first GST billing for India.',
  tone: 'violet',
};

export const NOT_FOUND: SeoRoute = {
  path: '/404',
  title: 'Page not found | Billing Baba',
  description: 'That page could not be found.',
  og: DEFAULT_OG,
  h1: 'Page not found',
  noindex: true,
  priority: 0,
  changefreq: 'yearly',
};

/** Pages that exist but must never be indexed (tokens, per-user content). */
const NOINDEX_PREFIXES = ['/invite/', '/invoice/', '/r/'];

export function routeFor(pathname: string): SeoRoute {
  const p = pathname.length > 1 ? pathname.replace(/\/+$/, '') : pathname;
  const hit = ROUTES.find((r) => r.path === p);
  if (hit) return hit;
  if (NOINDEX_PREFIXES.some((x) => p.startsWith(x))) {
    return {
      ...NOT_FOUND,
      path: p,
      title: 'Billing Baba',
      description: 'Billing Baba, offline-first GST billing, POS and inventory.',
      h1: 'Billing Baba',
    };
  }
  return { ...NOT_FOUND, path: p };
}

export const abs = (path: string) => `${ORIGIN}${path === '/' ? '/' : path}`;
export const ogUrl = (r: SeoRoute) => `${ORIGIN}/og/${r.og.key}.png`;

/* ───────── Head tags (shared by runtime + build) ───────── */

export type HeadTag =
  | { tag: 'title'; text: string }
  | { tag: 'meta'; attrs: Record<string, string> }
  | { tag: 'link'; attrs: Record<string, string> }
  | { tag: 'script'; attrs: Record<string, string>; text: string };

const org = {
  '@type': 'Organization',
  '@id': `${ORIGIN}/#organization`,
  name: SITE.name,
  url: `${ORIGIN}/`,
  logo: { '@type': 'ImageObject', url: `${ORIGIN}/brand/app-icon.png`, width: 512, height: 512 },
  email: SITE.supportEmail,
  legalName: LEGAL.entity,
  address: {
    '@type': 'PostalAddress',
    streetAddress: 'Plot No. 70, Mohit Complex, Napier Town, Bhawartal Ext., D-No. 1, Bhawartal',
    addressLocality: LEGAL.city,
    addressRegion: LEGAL.state,
    postalCode: LEGAL.postcode,
    addressCountry: 'IN',
  },
  contactPoint: [
    { '@type': 'ContactPoint', contactType: 'customer support', email: SITE.supportEmail, areaServed: 'IN', availableLanguage: ['en', 'hi'] },
    { '@type': 'ContactPoint', contactType: 'sales', email: SITE.salesEmail, areaServed: 'IN', availableLanguage: ['en', 'hi'] },
  ],
};

const website = {
  '@type': 'WebSite',
  '@id': `${ORIGIN}/#website`,
  url: `${ORIGIN}/`,
  name: SITE.name,
  inLanguage: 'en-IN',
  publisher: { '@id': `${ORIGIN}/#organization` },
};

const offers = PRICING.map((t) => ({
  '@type': 'Offer',
  name: `Billing Baba ${t.label}`,
  price: String(finalPrice(t)),
  priceCurrency: 'INR',
  url: `${ORIGIN}/pricing`,
  availability: 'https://schema.org/InStock',
}));

const OS_BY_PLATFORM: Record<string, string> = {
  windows: 'Windows 10 or later',
  macos: 'macOS 12 or later',
  android: 'Android',
  ios: 'iOS 15 or later',
};

export function jsonLdFor(r: SeoRoute): object[] {
  const url = abs(r.path);
  const graph: Record<string, unknown>[] = [];

  if (r.path === '/') graph.push(org, website);

  if (r.schema === 'software') {
    graph.push({
      '@type': 'SoftwareApplication',
      '@id': `${ORIGIN}/#software`,
      name: SITE.name,
      description:
        'Offline-first GST billing, POS and inventory software for Indian businesses. Works without internet and syncs to the cloud.',
      url: `${ORIGIN}/`,
      image: `${ORIGIN}/og/home.png`,
      applicationCategory: 'BusinessApplication',
      applicationSubCategory: 'Billing and invoicing',
      operatingSystem: 'Windows, macOS, Android, iOS',
      inLanguage: 'en-IN',
      publisher: { '@id': `${ORIGIN}/#organization` },
      offers: { '@type': 'AggregateOffer', priceCurrency: 'INR', lowPrice: String(Math.min(...PRICING.map(finalPrice))), highPrice: String(Math.max(...PRICING.map(finalPrice))), offerCount: offers.length, offers },
    });
  }

  if (r.schema === 'platform-software' && r.platformId) {
    graph.push({
      '@type': 'SoftwareApplication',
      name: `${SITE.name} for ${PLATFORMS.find((p) => p.id === r.platformId)?.name ?? ''}`.trim(),
      description: r.description,
      url,
      image: ogUrl(r),
      applicationCategory: 'BusinessApplication',
      operatingSystem: OS_BY_PLATFORM[r.platformId] ?? 'Windows, macOS, Android, iOS',
      publisher: { '@id': `${ORIGIN}/#organization` },
      offers: { '@type': 'AggregateOffer', priceCurrency: 'INR', lowPrice: String(Math.min(...PRICING.map(finalPrice))), highPrice: String(Math.max(...PRICING.map(finalPrice))), offerCount: offers.length, offers },
    });
  }

  const pageType = r.schema === 'about' ? 'AboutPage' : r.schema === 'contact' ? 'ContactPage' : 'WebPage';
  graph.push({
    '@type': pageType,
    '@id': `${url}#webpage`,
    url,
    name: r.title,
    description: r.description,
    inLanguage: 'en-IN',
    isPartOf: { '@id': `${ORIGIN}/#website` },
    primaryImageOfPage: { '@type': 'ImageObject', url: ogUrl(r), width: OG_WIDTH, height: OG_HEIGHT },
    ...(r.breadcrumbs ? { breadcrumb: { '@id': `${url}#breadcrumb` } } : {}),
  });

  if (r.breadcrumbs) {
    graph.push({
      '@type': 'BreadcrumbList',
      '@id': `${url}#breadcrumb`,
      itemListElement: r.breadcrumbs.map((b, i) => ({
        '@type': 'ListItem',
        position: i + 1,
        name: b.name,
        item: abs(b.path),
      })),
    });
  }

  if (r.faq?.length) {
    graph.push({
      '@type': 'FAQPage',
      '@id': `${url}#faq`,
      mainEntity: r.faq.map((f) => ({
        '@type': 'Question',
        name: f.q,
        acceptedAnswer: { '@type': 'Answer', text: f.a },
      })),
    });
  }

  return [{ '@context': 'https://schema.org', '@graph': graph }];
}

export function headTags(r: SeoRoute): HeadTag[] {
  const url = abs(r.path);
  const image = ogUrl(r);
  const alt = `${r.og.headline} Billing Baba`;
  const m = (attrs: Record<string, string>): HeadTag => ({ tag: 'meta', attrs });
  const tags: HeadTag[] = [
    { tag: 'title', text: r.title },
    m({ name: 'description', content: r.description }),
    m({
      name: 'robots',
      content: r.noindex ? 'noindex, nofollow' : 'index, follow, max-image-preview:large, max-snippet:-1, max-video-preview:-1',
    }),
    ...(r.noindex ? [] : [{ tag: 'link', attrs: { rel: 'canonical', href: url } } as HeadTag]),
    m({ property: 'og:type', content: 'website' }),
    m({ property: 'og:site_name', content: SITE.name }),
    m({ property: 'og:locale', content: 'en_IN' }),
    m({ property: 'og:title', content: r.title }),
    m({ property: 'og:description', content: r.description }),
    m({ property: 'og:url', content: url }),
    m({ property: 'og:image', content: image }),
    m({ property: 'og:image:secure_url', content: image }),
    m({ property: 'og:image:type', content: 'image/png' }),
    m({ property: 'og:image:width', content: String(OG_WIDTH) }),
    m({ property: 'og:image:height', content: String(OG_HEIGHT) }),
    m({ property: 'og:image:alt', content: alt }),
    m({ name: 'twitter:card', content: 'summary_large_image' }),
    m({ name: 'twitter:title', content: r.title }),
    m({ name: 'twitter:description', content: r.description }),
    m({ name: 'twitter:image', content: image }),
    m({ name: 'twitter:image:alt', content: alt }),
  ];
  if (!r.noindex) {
    for (const ld of jsonLdFor(r)) {
      tags.push({ tag: 'script', attrs: { type: 'application/ld+json' }, text: JSON.stringify(ld) });
    }
  }
  return tags;
}
