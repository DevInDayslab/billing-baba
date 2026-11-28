/**
 * Generates a branded 1200×630 Open Graph image for every route in the SEO table.
 *
 *   bun run og
 *
 * Output goes to public/og/<key>.png and is committed, so builds never depend on
 * font rendering at deploy time. Re-run after changing titles in src/site/seo.ts.
 */
import { Resvg } from '@resvg/resvg-js';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import satori from 'satori';
import { DEFAULT_OG, OG_HEIGHT, OG_WIDTH, ROUTES, type OgSpec } from '../src/site/seo';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = join(root, 'public', 'og');
mkdirSync(outDir, { recursive: true });

const font = (pkg: string, file: string) =>
  readFileSync(join(root, 'node_modules', '@fontsource', pkg, 'files', file));

const fonts = [
  { name: 'Bricolage', data: font('bricolage-grotesque', 'bricolage-grotesque-latin-800-normal.woff'), weight: 800 as const, style: 'normal' as const },
  { name: 'Bricolage', data: font('bricolage-grotesque', 'bricolage-grotesque-latin-700-normal.woff'), weight: 700 as const, style: 'normal' as const },
  { name: 'Instrument', data: font('instrument-sans', 'instrument-sans-latin-500-normal.woff'), weight: 500 as const, style: 'normal' as const },
  { name: 'Instrument', data: font('instrument-sans', 'instrument-sans-latin-400-normal.woff'), weight: 400 as const, style: 'normal' as const },
  { name: 'Mono', data: font('jetbrains-mono', 'jetbrains-mono-latin-700-normal.woff'), weight: 700 as const, style: 'normal' as const },
];

const logoUri = `data:image/png;base64,${readFileSync(join(root, 'public', 'brand', 'logo.png')).toString('base64')}`;

const TONES: Record<OgSpec['tone'], [string, string, string]> = {
  violet: ['#9b8cff', '#6338e0', '#321a8f'],
  amber: ['#ffd45e', '#ff9a1f', '#d9680a'],
  green: ['#7be495', '#18a24a', '#0d6b30'],
  red: ['#ff9bb0', '#e8432c', '#a5200f'],
  blue: ['#8fd3ff', '#2f7cf6', '#1b4fbf'],
  ink: ['#6a5fa8', '#2b2352', '#15112b'],
  pink: ['#ff9bb0', '#c026d3', '#7a1590'],
  teal: ['#7be495', '#0ea5a4', '#0a6b6a'],
};

type Node = { type: string; props: Record<string, unknown> };
const h = (type: string, style: Record<string, unknown>, children?: unknown, extra: Record<string, unknown> = {}): Node => ({
  type,
  props: { style: { display: 'flex', ...style }, children, ...extra },
});

/** Vector rupee sign, so we never depend on a font carrying U+20B9. */
function rupee(size: number, color: string, opacity = 1): Node {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" fill="none" stroke="${color}" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"><path d="M24 18H76M24 36H76M30 18H46C63 18 70 29 70 36C70 49 58 55 44 55H30L68 90"/></svg>`;
  return h('img', { opacity }, undefined, {
    src: `data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}`,
    width: size,
    height: size,
  });
}

function headlineSize(text: string) {
  const n = text.length;
  if (n <= 26) return 92;
  if (n <= 40) return 78;
  if (n <= 58) return 66;
  return 56;
}

function card(spec: OgSpec): Node {
  const [c1, c2, c3] = TONES[spec.tone];
  const size = headlineSize(spec.headline);

  const chip = (text: string) =>
    h(
      'div',
      { padding: '10px 18px', borderRadius: 999, background: '#ffffff', border: '1px solid rgba(21,17,43,0.1)', fontFamily: 'Instrument', fontWeight: 500, fontSize: 22, color: '#3a3260' },
      text,
    );

  const left = h(
    'div',
    { flexDirection: 'column', justifyContent: 'space-between', width: 700, height: '100%' },
    [
      h('div', { alignItems: 'center', gap: 16 }, [
        h(
          'div',
          { width: 68, height: 68, borderRadius: 18, background: '#ffffff', alignItems: 'center', justifyContent: 'center', overflow: 'hidden', border: '1px solid rgba(21,17,43,0.08)' },
          h('img', {}, undefined, { src: logoUri, width: 76, height: 76 }),
        ),
        h('div', { fontFamily: 'Bricolage', fontWeight: 700, fontSize: 38, letterSpacing: -1.5, color: '#15112b' }, 'Billing Baba'),
      ]),
      h('div', { flexDirection: 'column', gap: 22 }, [
        h(
          'div',
          { alignSelf: 'flex-start', padding: '8px 18px', borderRadius: 999, background: '#ffffff', border: '1px solid rgba(21,17,43,0.1)', fontFamily: 'Mono', fontWeight: 700, fontSize: 20, letterSpacing: 1.5, color: c2, textTransform: 'uppercase' },
          spec.kicker,
        ),
        h(
          'div',
          { fontFamily: 'Bricolage', fontWeight: 800, fontSize: size, lineHeight: 0.98, letterSpacing: -size * 0.045, color: '#15112b' },
          spec.headline,
        ),
      ]),
      h('div', { alignItems: 'center', gap: 12 }, [
        chip('Windows'),
        chip('Mac'),
        chip('Android'),
        chip('iOS'),
        h('div', { marginLeft: 8, fontFamily: 'Instrument', fontWeight: 500, fontSize: 24, color: '#6a6385' }, 'billingbaba.com'),
      ]),
    ],
  );

  const tilted = h(
    'div',
    {
      position: 'absolute',
      right: 24,
      top: 84,
      width: 440,
      height: 470,
      borderRadius: 56,
      transform: 'rotate(6deg)',
      backgroundImage: `linear-gradient(155deg, ${c1} 0%, ${c2} 55%, ${c3} 100%)`,
      overflow: 'hidden',
    },
    [
      h('div', { position: 'absolute', left: 30, top: -10 }, rupee(420, '#ffffff', 0.3)),
      h(
        'div',
        {
          position: 'absolute',
          left: 26,
          bottom: 46,
          width: 262,
          padding: 20,
          borderRadius: 28,
          background: '#ffffff',
          flexDirection: 'column',
          gap: 12,
          boxShadow: '0 24px 40px rgba(21,17,43,0.25)',
        },
        [
          h('div', { width: 90, height: 10, borderRadius: 5, background: '#d8cbff' }),
          h('div', { width: '100%', height: 10, borderRadius: 5, background: '#e6e6ee' }),
          h('div', { width: '72%', height: 10, borderRadius: 5, background: '#e6e6ee' }),
          h('div', { alignItems: 'flex-end', justifyContent: 'space-between', marginTop: 6 }, [
            h('div', { fontFamily: 'Mono', fontWeight: 700, fontSize: 30, color: '#15112b' }, [h('div', { alignItems: 'center' }, [rupee(30, '#15112b'), h('span', {}, '4,250')])]),
            h(
              'div',
              { fontFamily: 'Bricolage', fontWeight: 800, fontSize: 20, letterSpacing: 2, color: '#e8432c', border: '3px solid #e8432c', borderRadius: 8, padding: '2px 8px', transform: 'rotate(-10deg)' },
              'PAID',
            ),
          ]),
        ],
      ),
    ],
  );

  // resvg panics on blurred shadows around rotated clipped boxes, so fake depth with a flat layer.
  const depth = h('div', {
    position: 'absolute',
    right: 2,
    top: 112,
    width: 440,
    height: 470,
    borderRadius: 56,
    transform: 'rotate(6deg)',
    background: 'rgba(50,26,143,0.16)',
  });

  return h(
    'div',
    {
      width: OG_WIDTH,
      height: OG_HEIGHT,
      position: 'relative',
      padding: '64px 72px',
      backgroundColor: '#f1f1f5',
      backgroundImage:
        'radial-gradient(ellipse at 100% 0%, rgba(139,106,232,0.22) 0%, rgba(139,106,232,0) 55%), radial-gradient(ellipse at 0% 100%, rgba(90,200,250,0.2) 0%, rgba(90,200,250,0) 50%)',
      overflow: 'hidden',
    },
    [left, depth, tilted],
  );
}

const specs = new Map<string, OgSpec>();
specs.set(DEFAULT_OG.key, DEFAULT_OG);
for (const r of ROUTES) if (!specs.has(r.og.key)) specs.set(r.og.key, r.og);

let count = 0;
for (const [key, spec] of specs) {
  const svg = await satori(card(spec) as never, { width: OG_WIDTH, height: OG_HEIGHT, fonts });
  const png = new Resvg(svg, { fitTo: { mode: 'width', value: OG_WIDTH } }).render().asPng();
  writeFileSync(join(outDir, `${key}.png`), png);
  count++;
}
console.log(`Generated ${count} OG images in public/og`);
