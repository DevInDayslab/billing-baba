/**
 * Generates favicons, apple-touch-icon and PWA icons from the brand logo.
 *   bun run icons
 */
import { Resvg } from '@resvg/resvg-js';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const pub = join(root, 'public');
const logo = readFileSync(join(pub, 'brand', 'logo.png')).toString('base64');

/** White rounded tile with the logo, so icons stay legible on any background. */
function icon(size: number, radiusPct = 0.22, pad = 0.04) {
  const r = size * radiusPct;
  const inner = size * (1 - pad * 2);
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 ${size} ${size}">
    <rect width="${size}" height="${size}" rx="${r}" fill="#ffffff"/>
    <image href="data:image/png;base64,${logo}" x="${size * pad}" y="${size * pad}" width="${inner}" height="${inner}" preserveAspectRatio="xMidYMid meet"/>
  </svg>`;
  return new Resvg(svg, { fitTo: { mode: 'width', value: size } }).render().asPng();
}

/*
 * public/icon.svg, the vector logo, is the main tab icon. The files below are fallbacks.
 *
 * The tab icons (favicon.ico, favicon-16.png, favicon-32.png) are not generated here:
 * resvg's downscaling leaves a logo this detailed soft at 16-48px. They are made with
 * ImageMagick's Lanczos filter and light sharpening, then committed. For each size s
 * (16, 32, 48), with inner = s*31/32 and r = s*7/32, both rounded down:
 *
 *   magick -size ${s}x${s} xc:none -fill white -draw "roundrectangle 0,0 $((s-1)),$((s-1)) $r,$r" \\
 *     \\( public/brand/logo.png -trim +repage -filter Lanczos -resize ${inner}x${inner} \\
 *        -unsharp 0x0.6+0.9+0.01 \\) -gravity center -composite -strip PNG32:favicon-${s}.png
 *
 *   magick favicon-16.png favicon-32.png favicon-48.png public/favicon.ico
 */

const out: Record<string, Buffer> = {
  'apple-touch-icon.png': icon(180, 0, 0.06), // iOS rounds the corners itself
  'icon-192.png': icon(192),
  'icon-512.png': icon(512),
};
for (const [name, buf] of Object.entries(out)) writeFileSync(join(pub, name), buf);

console.log('Generated icons in public/');
