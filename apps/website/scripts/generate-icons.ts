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

/** Tab-size mark: the detailed logo is unreadable at 16-32px, so use a bold violet rupee tile. */
function tab(size: number) {
  const r = size * 0.24;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 100 100">
    <defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#8b6ae8"/><stop offset="1" stop-color="#4a27c0"/></linearGradient></defs>
    <rect width="100" height="100" rx="${(r / size) * 100}" fill="url(#g)"/>
    <path d="M27 24H73M27 41H73M33 24H46C62 24 69 34 69 41C69 53 58 58 45 58H33L67 84" fill="none" stroke="#fff" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
  </svg>`;
  return new Resvg(svg, { fitTo: { mode: 'width', value: size } }).render().asPng();
}

const out: Record<string, Buffer> = {
  'favicon-16.png': tab(16),
  'favicon-32.png': tab(32),
  'apple-touch-icon.png': icon(180, 0, 0.06), // iOS rounds the corners itself
  'icon-192.png': icon(192),
  'icon-512.png': icon(512),
};
for (const [name, buf] of Object.entries(out)) writeFileSync(join(pub, name), buf);

// favicon.ico: a single 32x32 PNG-in-ICO
const png = out['favicon-32.png'];
const header = Buffer.alloc(22);
header.writeUInt16LE(0, 0);
header.writeUInt16LE(1, 2);
header.writeUInt16LE(1, 4);
header.writeUInt8(32, 6);
header.writeUInt8(32, 7);
header.writeUInt16LE(1, 10);
header.writeUInt16LE(32, 12);
header.writeUInt32LE(png.length, 14);
header.writeUInt32LE(22, 18);
writeFileSync(join(pub, 'favicon.ico'), Buffer.concat([header, png]));

console.log('Generated icons in public/');
