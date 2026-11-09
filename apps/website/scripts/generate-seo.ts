/**
 * Post-build SEO step. For every route in src/site/seo.ts it writes a static HTML
 * file (dist/<route>/index.html) containing the correct <title>, description,
 * canonical, robots, Open Graph, Twitter and JSON-LD tags plus a crawlable
 * <noscript> snapshot of the page. Social scrapers and non-JS crawlers read these;
 * browsers hydrate the SPA over them. Also writes dist/sitemap.xml.
 *
 * Never fails the build: SEO output is additive, the SPA still works without it.
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { FEATURES, INDUSTRIES, PLATFORMS, SITE } from '../src/site/data';
import { ORIGIN, ROUTES, abs, headTags, routeFor, type HeadTag, type SeoRoute } from '../src/site/seo';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const dist = join(root, 'dist');

const esc = (s: string) =>
  s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const escText = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
/** JSON inside <script> must not be able to close the tag. */
const safeJson = (s: string) => s.replace(/</g, '\\u003c');

function renderTag(t: HeadTag): string {
  if (t.tag === 'title') return `<title>${escText(t.text)}</title>`;
  const attrs = Object.entries(t.attrs)
    .map(([k, v]) => `${k}="${esc(v)}"`)
    .join(' ');
  if (t.tag === 'script') return `<script ${attrs} data-seo="1">${safeJson(t.text)}</script>`;
  return `<${t.tag} ${attrs} data-seo="1" />`;
}

function navLinks(): string {
  const links: [string, string][] = [
    ['Features', '/features'],
    ['Pricing', '/pricing'],
    ['Download', '/download'],
    ['Compare', '/compare'],
    ['Support', '/support'],
    ['About', '/about'],
    ['Contact', '/contact'],
  ];
  return links.map(([n, p]) => `<a href="${p}">${n}</a>`).join(' · ');
}

function snapshot(r: SeoRoute): string {
  const sections = (r.sections ?? [])
    .map(
      (s) =>
        `<section><h2>${escText(s.heading)}</h2><ul>${s.items
          .map((i) => `<li>${i.path ? `<a href="${i.path}">${escText(i.text)}</a>` : escText(i.text)}</li>`)
          .join('')}</ul></section>`,
    )
    .join('');
  const faq = r.faq?.length
    ? `<section><h2>Frequently asked questions</h2>${r.faq
        .map((f) => `<h3>${escText(f.q)}</h3><p>${escText(f.a)}</p>`)
        .join('')}</section>`
    : '';
  const crumbs = r.breadcrumbs
    ? `<nav aria-label="Breadcrumb">${r.breadcrumbs.map((b) => `<a href="${b.path}">${escText(b.name)}</a>`).join(' / ')}</nav>`
    : '';
  const platforms = PLATFORMS.map((p) => `<a href="/download/${p.slug}">${p.name}</a>`).join(' · ');
  return `<noscript><header><a href="/">Billing Baba</a><nav aria-label="Primary">${navLinks()}</nav></header>${crumbs}<main><h1>${escText(
    r.h1,
  )}</h1><p>${escText(r.description)}</p>${sections}${faq}</main><footer><p>Available for ${platforms}.</p><p>Billing Baba is powered by <a href="https://www.devindays.com">DevInDays</a>. Contact <a href="mailto:${SITE.supportEmail}">${SITE.supportEmail}</a>.</p></footer></noscript>`;
}

function build(template: string, r: SeoRoute): string {
  let html = template.replace(/<title>[\s\S]*?<\/title>\s*/i, '');
  const head = headTags(r).map(renderTag).join('\n    ');
  html = html.replace('</head>', `    ${head}\n  </head>`);
  html = html.replace('<div id="root"></div>', `<div id="root"></div>\n    ${snapshot(r)}`);
  return html;
}

function sitemap(routes: SeoRoute[]): string {
  const lastmod = new Date().toISOString().slice(0, 10);
  const urls = routes
    .filter((r) => !r.noindex)
    .map(
      (r) =>
        `  <url>\n    <loc>${abs(r.path)}</loc>\n    <lastmod>${lastmod}</lastmod>\n    <changefreq>${r.changefreq}</changefreq>\n    <priority>${r.priority.toFixed(1)}</priority>\n  </url>`,
    )
    .join('\n');
  return `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls}\n</urlset>\n`;
}

try {
  const templatePath = join(dist, 'index.html');
  if (!existsSync(templatePath)) throw new Error('dist/index.html not found. Run vite build first.');
  const template = readFileSync(templatePath, 'utf8');

  let written = 0;
  for (const r of ROUTES) {
    const out = r.path === '/' ? templatePath : join(dist, r.path, 'index.html');
    mkdirSync(dirname(out), { recursive: true });
    // The home page overwrites the template, so always build from the pristine copy.
    writeFileSync(out, build(template, r));
    written++;
  }
  // SPA fallback for tokenised / unknown URLs (see vercel.json rewrite): noindex, no canonical.
  writeFileSync(join(dist, 'app-shell.html'), build(template, routeFor('/__app-shell__')));
  writeFileSync(join(dist, 'sitemap.xml'), sitemap(ROUTES));
  console.log(`SEO: wrote ${written} static pages and sitemap.xml for ${ORIGIN} (${FEATURES.length} features, ${INDUSTRIES.length} industries).`);
} catch (e) {
  console.warn(`WARN seo: ${e instanceof Error ? e.message : String(e)}`);
}
