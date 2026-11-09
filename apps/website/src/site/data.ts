/**
 * Single source of truth for marketing content.
 * Claims here are limited to what the product docs / PRD / app modules support.
 * Anything not shipped yet is marked `soon: true`.
 */

export const SITE = {
  name: 'Billing Baba',
  url: 'https://billingbaba.com',
  supportEmail: 'support@billingbaba.com',
  salesEmail: 'hello@billingbaba.com',
  tagline: 'GST billing that keeps working when the internet doesn’t.',
  playStoreUrl: (import.meta.env?.VITE_PLAY_STORE_URL as string | undefined)?.trim() || '',
  appStoreUrl: (import.meta.env?.VITE_APP_STORE_URL as string | undefined)?.trim() || '',
  macDownloadUrl: (import.meta.env?.VITE_MAC_DOWNLOAD_URL as string | undefined)?.trim() || '',
};

export const aiNotifyHref = `mailto:${SITE.supportEmail}?subject=${encodeURIComponent(
  'Notify me: Billing Baba WhatsApp AI',
)}&body=${encodeURIComponent('Please tell me when the WhatsApp AI assistant is live.')}`;

/* ───────── Platforms ───────── */

export type PlatformId = 'windows' | 'macos' | 'android' | 'ios';

export type Platform = {
  id: PlatformId;
  slug: string;
  name: string;
  short: string;
  kind: 'Desktop' | 'Mobile';
  cta: string;
  requirement: string;
  blurb: string;
  steps: string[];
  tone: string;
  shadow: string;
};

export const PLATFORMS: Platform[] = [
  {
    id: 'windows',
    slug: 'windows',
    name: 'Windows',
    short: 'Windows',
    kind: 'Desktop',
    cta: 'Download for Windows',
    requirement: 'Windows 10 or later, 64-bit',
    blurb:
      'The full counter experience. Keyboard-first billing, barcode scanners, thermal and A4 printing, all running locally.',
    steps: [
      'Download the installer and run it.',
      'If Windows SmartScreen appears, choose More info, then Run anyway.',
      'Sign in, add your business details and start billing.',
    ],
    tone: 'linear-gradient(160deg,#5ac8fa,#2f7cf6)',
    shadow: 'rgb(47 124 246 / 55%)',
  },
  {
    id: 'macos',
    slug: 'mac',
    name: 'macOS',
    short: 'Mac',
    kind: 'Desktop',
    cta: 'Download for Mac',
    requirement: 'macOS 12 Monterey or later',
    blurb:
      'The same fast billing on your Mac. Native performance, offline-first, and in sync with your phone.',
    steps: [
      'Download the Billing Baba disk image.',
      'Drag Billing Baba into your Applications folder.',
      'Open it, sign in and start billing.',
    ],
    tone: 'linear-gradient(160deg,#9b8cff,#6338e0)',
    shadow: 'rgb(99 56 224 / 55%)',
  },
  {
    id: 'android',
    slug: 'android',
    name: 'Android',
    short: 'Android',
    kind: 'Mobile',
    cta: 'Get it on Google Play',
    requirement: 'Android phones and tablets',
    blurb:
      'Bill from the store floor, check dues on the go and share invoices straight from your phone.',
    steps: [
      'Open Google Play and search for Billing Baba.',
      'Install and sign in with the same account you use on desktop.',
      'Your items, parties and invoices sync across.',
    ],
    tone: 'linear-gradient(160deg,#7be495,#1f8a4c)',
    shadow: 'rgb(31 138 76 / 55%)',
  },
  {
    id: 'ios',
    slug: 'ios',
    name: 'iPhone & iPad',
    short: 'iOS',
    kind: 'Mobile',
    cta: 'Download on the App Store',
    requirement: 'iOS 15 or later',
    blurb:
      'A pocket-sized counter for iPhone and iPad. Offline-first, so it works in the godown and the market too.',
    steps: [
      'Open the App Store and search for Billing Baba.',
      'Install and sign in with the same account you use on desktop.',
      'Your items, parties and invoices sync across.',
    ],
    tone: 'linear-gradient(160deg,#ffcf6e,#ff8a1f)',
    shadow: 'rgb(255 138 31 / 55%)',
  },
];

export const platformBySlug = (slug?: string) => PLATFORMS.find((p) => p.slug === slug);

export function platformLink(id: PlatformId): string | null {
  if (id === 'android') return SITE.playStoreUrl || null;
  if (id === 'ios') return SITE.appStoreUrl || null;
  if (id === 'macos') return SITE.macDownloadUrl || null;
  return null; // windows resolves through the release manifest
}

/* ───────── Features ───────── */

export type Feature = {
  slug: string;
  icon: string; // key into icon map
  title: string;
  kicker: string;
  summary: string;
  headline: string;
  lede: string;
  points: { title: string; body: string; soon?: boolean }[];
  tone: string;
  shadow: string;
  mock: 'pos' | 'invoice' | 'inventory' | 'parties' | 'gst' | 'sync' | 'reports' | 'pricing' | 'team' | 'bank' | 'ai';
  /** Not shipped yet: shown with a Coming soon badge. */
  soon?: boolean;
};

export const FEATURES: Feature[] = [
  {
    slug: 'pos',
    icon: 'cash-register',
    title: 'Counter POS',
    kicker: 'Point of sale',
    summary: 'A clutter-free billing screen built for the keyboard, the barcode scanner and a queue at the counter.',
    headline: 'A checkout your staff can run with their eyes closed.',
    lede: 'Scan, type, Enter, done. The POS screen is designed for people who bill fifty times a day and do not want to touch the mouse.',
    points: [
      { title: 'Keyboard-first', body: 'Tab, Enter and function-key shortcuts for the whole flow, so billing never slows down.' },
      { title: 'Barcode-ready items', body: 'Give every item a barcode, then find and add it to a bill in a blink.' },
      { title: 'Right price, automatically', body: 'The price follows the customer’s tier, so staff never have to remember who gets what.' },
      { title: 'Works with no internet', body: 'Every bill is saved on the device first. A dropped connection never stops a sale.' },
    ],
    tone: 'linear-gradient(160deg,#9b8cff,#6338e0)',
    shadow: 'rgb(99 56 224 / 55%)',
    mock: 'pos',
  },
  {
    slug: 'invoicing',
    icon: 'receipt',
    title: 'GST invoicing',
    kicker: 'Sales',
    summary: 'Tax invoices, bills of supply, estimates, challans and credit notes, with CGST, SGST and IGST worked out for you.',
    headline: 'GST invoices that are right the first time.',
    lede: 'Billing Baba picks CGST, SGST or IGST from the customer’s state, numbers your invoices in sequence and keeps every document linked.',
    points: [
      { title: 'The whole sales lifecycle', body: 'Estimates, delivery challans, tax invoices, bills of supply and sales returns in one place.' },
      { title: 'Convert in one click', body: 'Turn an estimate or a challan into an invoice without retyping a single line.' },
      { title: 'Share a link', body: 'Send customers a clean invoice link they can open on any phone, no app needed.' },
      { title: 'Plain bill to GST invoice', body: 'Did a deal on a plain bill? Convert it into a formal GST invoice with the right tax and a proper number.' },
    ],
    tone: 'linear-gradient(160deg,#ffcf6e,#ff8a1f)',
    shadow: 'rgb(255 138 31 / 55%)',
    mock: 'invoice',
  },
  {
    slug: 'inventory',
    icon: 'boxes',
    title: 'Inventory',
    kicker: 'Stock',
    summary: 'Know what is on the shelf, what is running low and what each item really costs you.',
    headline: 'Stock that tells the truth.',
    lede: 'Stock moves automatically with every sale and purchase. Low-stock alerts reach you before the shelf is empty.',
    points: [
      { title: 'Import in minutes', body: 'Bring thousands of items in from an Excel or CSV sheet instead of typing them again.' },
      { title: 'Units that match how you trade', body: 'Buy in boxes, sell in pieces. Billing Baba handles the conversion.' },
      { title: 'Low-stock alerts', body: 'Set a minimum for any item and get warned before you run out.' },
      { title: 'Know where it is', body: 'Record the rack and shelf for each item, with a photo, so a new helper finds things fast.' },
    ],
    tone: 'linear-gradient(160deg,#7be495,#1f8a4c)',
    shadow: 'rgb(31 138 76 / 55%)',
    mock: 'inventory',
  },
  {
    slug: 'parties',
    icon: 'users',
    title: 'Parties & udhaar',
    kicker: 'Customers and suppliers',
    summary: 'Every customer and supplier ledger, with what they owe, what you owe and a nudge when it is overdue.',
    headline: 'Know who owes you. Get it back sooner.',
    lede: 'A live ledger for every party, with credit limits that protect you and reminders that do the awkward asking for you.',
    points: [
      { title: 'Receivable and payable at a glance', body: 'See total cash to collect against total cash you owe, then tap through to the party ledger.' },
      { title: 'Credit limits', body: 'Set a ceiling per customer and get warned before an invoice crosses it.' },
      { title: 'One-tap reminders', body: 'Send an outstanding balance reminder over WhatsApp or SMS.' },
      { title: 'Loyalty points', body: 'Reward regulars with points they can redeem on their next bill.' },
    ],
    tone: 'linear-gradient(160deg,#ff9bb0,#e8432c)',
    shadow: 'rgb(232 67 44 / 50%)',
    mock: 'parties',
  },
  {
    slug: 'gst-reports',
    icon: 'file-text',
    title: 'GST & tax reports',
    kicker: 'Compliance',
    summary: 'Return-ready GST and tax reports you can hand straight to your accountant.',
    headline: 'Month-end without the midnight oil.',
    lede: 'Because every bill already carries the right tax, your GST reports are ready when the due date is.',
    points: [
      { title: 'Return-ready reports', body: 'Sales, purchase and tax summaries organised the way your return needs them.' },
      { title: 'Share with your CA', body: 'Export clean reports and send them, instead of a shoebox of bills.' },
      { title: 'HSN and SAC lookup', body: 'A built-in HSN and SAC master so tax codes are one search away.' },
      { title: 'Always reconcilable', body: 'Every figure traces back to the invoice it came from.' },
    ],
    tone: 'linear-gradient(160deg,#5ac8fa,#2f7cf6)',
    shadow: 'rgb(47 124 246 / 55%)',
    mock: 'gst',
  },
  {
    slug: 'offline-sync',
    icon: 'wifi-off',
    title: 'Offline-first sync',
    kicker: 'Reliability',
    summary: 'Everything is saved on your device first, then synced to the cloud the moment you are back online.',
    headline: 'The internet is optional.',
    lede: 'Billing Baba keeps its own database on every device. Bill through a power cut or a dead zone and it catches up by itself.',
    points: [
      { title: 'Local first', body: 'Every bill lands in a database on your device before anything else happens.' },
      { title: 'Automatic cloud sync', body: 'When you are online, changes sync across your devices in the background.' },
      { title: 'A status you can trust', body: 'A small indicator always shows whether you are synced or saving locally.' },
      { title: 'Cloud backup', body: 'Your data is backed up to the cloud, and restoring on a new device is simple.' },
    ],
    tone: 'linear-gradient(160deg,#9b8cff,#321a8f)',
    shadow: 'rgb(50 26 143 / 55%)',
    mock: 'sync',
  },
  {
    slug: 'reports',
    icon: 'chart',
    title: 'Reports & insights',
    kicker: 'Business health',
    summary: 'Profit and loss, stock valuation and a day book, so you can see how the business is really doing.',
    headline: 'See the business, not just the bills.',
    lede: 'From today’s cash drawer to the year’s profit, the numbers update as you trade.',
    points: [
      { title: 'Profit and loss', body: 'Sales margins and recorded expenses, combined into a real net profit.' },
      { title: 'Day book', body: 'Every transaction of the day in order, for a clean cash-drawer reconciliation.' },
      { title: 'Stock valuation', body: 'Know what your inventory is worth right now.' },
      { title: 'Spot trends early', body: 'Top-selling items, sales over time and cash flow on one dashboard.' },
    ],
    tone: 'linear-gradient(160deg,#ffcf6e,#f59e0b)',
    shadow: 'rgb(245 158 11 / 55%)',
    mock: 'reports',
  },
  {
    slug: 'smart-pricing',
    icon: 'tag',
    title: 'Smart pricing',
    kicker: 'Only in Billing Baba',
    summary: 'Customer tiers, a printed market price, price history and a guard against billing two different rates.',
    headline: 'End the “last time it was cheaper” argument.',
    lede: 'Set the price once per customer tier and let Billing Baba apply it, show the market price and warn staff when a rate does not match what the customer paid before.',
    points: [
      { title: 'Tier-based pricing', body: 'Walk-ins, regulars and wholesalers each get their own price, applied automatically.' },
      { title: 'Market price on the bill', body: 'Show the going rate next to your price and make the discount visible.', soon: true },
      { title: 'Price history', body: 'Every price change is logged with a date, so you can explain a hike with facts.' },
      { title: 'Price guard', body: 'If an item is billed at a different rate than the customer last paid, staff see a warning first.' },
      { title: 'Find alternatives', body: 'Swap a whole quotation to another brand in one go, with quantities kept.' },
    ],
    tone: 'linear-gradient(160deg,#ff9bb0,#c026d3)',
    shadow: 'rgb(192 38 211 / 45%)',
    mock: 'pricing',
  },
  {
    slug: 'team',
    icon: 'team',
    title: 'Team & tasks',
    kicker: 'Collaboration',
    summary: 'Invite your staff, keep a daily to-do list and stay on top of what needs doing today.',
    headline: 'Everyone on the same page.',
    lede: 'Invite people to your business, keep a task list on the dashboard and let smart alerts tell you what needs attention.',
    points: [
      { title: 'Invite your team', body: 'Send an invite link and bring staff into your business in a few taps.' },
      { title: 'A to-do list that lives in the app', body: 'Follow up with a customer, dispatch an order, restock an item. Tick it off when done.' },
      { title: 'Smart alerts', body: 'Overdue payments and low stock surface on the dashboard before you go looking.' },
      { title: 'Recycle bin', body: 'Deleted something by mistake? Bring it back.' },
    ],
    tone: 'linear-gradient(160deg,#7be495,#0ea5a4)',
    shadow: 'rgb(14 165 164 / 50%)',
    mock: 'team',
  },
  {
    slug: 'banking',
    icon: 'bank',
    title: 'Banking & expenses',
    kicker: 'Money in and out',
    summary: 'Track bank accounts, statements, expenses and loans next to your sales.',
    headline: 'Every rupee, accounted for.',
    lede: 'Keep bank accounts, expenses and loans in the same place as your invoices, so profit is a number you can trust.',
    points: [
      { title: 'Bank accounts and statements', body: 'Record and review money movement across your accounts.' },
      { title: 'Expense tracking', body: 'Categorise rent, power, salaries and everything else that eats into profit.' },
      { title: 'Loans', body: 'Keep track of loans taken and given alongside everything else.' },
      { title: 'One source of truth', body: 'Cash, bank and credit all flow into the same reports.' },
    ],
    tone: 'linear-gradient(160deg,#5ac8fa,#6338e0)',
    shadow: 'rgb(99 56 224 / 50%)',
    mock: 'bank',
  },
  {
    slug: 'whatsapp-ai',
    icon: 'sparkle',
    title: 'WhatsApp AI assistant',
    kicker: 'Coming soon',
    soon: true,
    summary: 'Chat with Billing Baba on WhatsApp. Send a purchase bill photo, ask for reports and check dues without opening the app.',
    headline: 'Run your store from a WhatsApp chat.',
    lede: 'Message Billing Baba AI the way you message a person. Upload a purchase bill, ask how today went or who still owes you, and it does the work in your app.',
    points: [
      { title: 'Upload a purchase bill', body: 'Send a photo or PDF of a supplier bill. The assistant reads the items, quantities and prices and lines them up as a purchase entry for you to confirm.' },
      { title: 'Ask for reports in plain words', body: 'Ask “aaj ki sale kitni hui?” or “GST summary bhej do” and get the answer, or the report file, right in the chat.' },
      { title: 'Check who owes you', body: 'Ask for pending dues and nudge a customer with a reminder, without leaving WhatsApp.' },
      { title: 'You stay in control', body: 'Nothing is saved until you confirm it. Every action shows up in your Billing Baba app like any other entry.' },
      { title: 'Hindi or English', body: 'Talk the way you talk at the counter. Hindi, English or a mix of both.' },
    ],
    tone: 'linear-gradient(160deg,#58e08a,#18a24a)',
    shadow: 'rgb(24 162 74 / 55%)',
    mock: 'ai',
  },
];

export const featureBySlug = (slug?: string) => FEATURES.find((f) => f.slug === slug);

/* ───────── Industries ───────── */

export type Industry = {
  slug: string;
  name: string;
  emoji: string;
  headline: string;
  lede: string;
  pains: { title: string; body: string }[];
  uses: string[];
};

export const INDUSTRIES: Industry[] = [
  {
    slug: 'retail',
    name: 'Retail & kirana',
    emoji: '🛒',
    headline: 'Built for the counter that never stops.',
    lede: 'Fast barcode billing, honest stock and a ledger for every regular customer, even when the connection drops.',
    pains: [
      { title: 'Queues at peak hours', body: 'Keyboard and scanner billing keeps the line moving.' },
      { title: 'Udhaar that gets forgotten', body: 'Every customer’s balance is one tap away, with a reminder ready to send.' },
      { title: 'Surprise stock-outs', body: 'Low-stock alerts warn you before the shelf is bare.' },
    ],
    uses: ['Barcode POS', 'Customer ledger', 'Low-stock alerts', 'Loyalty points'],
  },
  {
    slug: 'wholesale',
    name: 'Wholesale & distribution',
    emoji: '📦',
    headline: 'Boxes in, pieces out, tiers for everyone.',
    lede: 'Handle multi-unit stock, tier pricing for different buyers and delivery challans, with receivables you can actually chase.',
    pains: [
      { title: 'Different prices for different buyers', body: 'Set tiers once and let the bill apply them.' },
      { title: 'Goods leave before the bill is raised', body: 'Delivery challans move stock now and convert to an invoice later.' },
      { title: 'Large outstanding balances', body: 'Credit limits and reminders keep dues under control.' },
    ],
    uses: ['Tier pricing', 'Delivery challans', 'Multi-unit stock', 'Credit limits'],
  },
  {
    slug: 'hardware-electrical',
    name: 'Hardware & electrical',
    emoji: '🔌',
    headline: 'Quotes that survive “show me another brand”.',
    lede: 'Big quotations, many SKUs, brand-by-brand pricing and customers who negotiate. Billing Baba keeps your rates consistent and your quotes fast.',
    pains: [
      { title: 'Long quotations', body: 'Build a quote once and convert it to an invoice in a click.' },
      { title: 'Staff quoting different rates', body: 'The price guard warns when a rate differs from what the customer paid before.' },
      { title: 'Thousands of SKUs', body: 'Bulk import and search keep a huge catalogue manageable.' },
    ],
    uses: ['Estimates to invoice', 'Price guard', 'Bulk import', 'Shelf locations'],
  },
  {
    slug: 'services',
    name: 'Service businesses',
    emoji: '🛠️',
    headline: 'Bill for work, not just products.',
    lede: 'Mix services and goods on one invoice, track what customers owe and keep your books ready for the accountant.',
    pains: [
      { title: 'Services with no stock', body: 'Mark an item as a service and stock tracking stays out of the way.' },
      { title: 'Chasing payments', body: 'Send a reminder with the exact amount due.' },
      { title: 'Messy books at year-end', body: 'Expenses, invoices and GST reports live in one place.' },
    ],
    uses: ['Service items', 'Estimates', 'Expense tracking', 'GST reports'],
  },
];

export const industryBySlug = (slug?: string) => INDUSTRIES.find((i) => i.slug === slug);

/* ───────── Pricing ───────── */

export type PricingTier = {
  months: number;
  label: string;
  original: number;
  discountPct: number;
  highlight?: boolean;
  note?: string;
};

export const PRICING: PricingTier[] = [
  { months: 1, label: '1 Month', original: 1000, discountPct: 0 },
  { months: 3, label: '3 Months', original: 3000, discountPct: 10 },
  { months: 6, label: '6 Months', original: 6000, discountPct: 15 },
  { months: 12, label: '12 Months', original: 12000, discountPct: 25, highlight: true, note: 'Best value' },
];

export const finalPrice = (t: PricingTier) => Math.round(t.original * (1 - t.discountPct / 100));
export const perMonth = (t: PricingTier) => Math.round(finalPrice(t) / t.months);
export const savings = (t: PricingTier) => t.original - finalPrice(t);

export const inr = (n: number) => `₹${n.toLocaleString('en-IN')}`;

/* ───────── FAQ ───────── */

export type Faq = { q: string; a: string };

export const FAQS: Faq[] = [
  {
    q: 'Does Billing Baba really work without internet?',
    a: 'Yes. Every device keeps its own local database, so you can create bills, record payments and manage stock with no connection at all. When you are back online, your changes sync to the cloud and across your devices automatically.',
  },
  {
    q: 'Which devices can I run it on?',
    a: 'Windows and macOS on the desktop, and Android and iOS on mobile. Sign in with the same account everywhere and your data follows you.',
  },
  {
    q: 'Do I need to be GST registered?',
    a: 'No. You can issue tax invoices with CGST, SGST and IGST if you are registered, or simple bills of supply if you are not. Billing Baba handles both.',
  },
  {
    q: 'Can I bring in my existing items and customers?',
    a: 'Yes. Import items and parties in bulk from an Excel or CSV sheet instead of typing them again.',
  },
  {
    q: 'Is my data safe?',
    a: 'Your data lives on your device first and is backed up to the cloud when you are online. You can restore it on a new device by signing in.',
  },
  {
    q: 'Why does Windows show a SmartScreen warning?',
    a: 'Our Windows installer is not code-signed yet, so Windows may show an “Unknown publisher” prompt. Choose More info, then Run anyway. Only ever download Billing Baba from billingbaba.com.',
  },
  {
    q: 'Can my staff use it too?',
    a: 'Yes. Invite your team to your business and they can bill and manage stock from their own devices.',
  },
  {
    q: 'What is the WhatsApp AI assistant?',
    a: 'It is a coming-soon feature that lets you chat with Billing Baba on WhatsApp: upload a purchase bill, ask for reports and check dues by messaging. It is not live yet. Email support@billingbaba.com to be told the moment it launches.',
  },
  {
    q: 'How do I get help?',
    a: 'Email support@billingbaba.com and the team will get back to you. You will also find setup guides on the support page.',
  },
];

export const PRICING_FAQS: Faq[] = [
  {
    q: 'Which plan should I pick?',
    a: 'If you are just trying Billing Baba, start with one month. If you already know you will use it, the 12-month plan costs ₹750 a month instead of ₹1,000.',
  },
  {
    q: 'Are prices inclusive of GST?',
    a: 'Please confirm the tax treatment with our team at checkout. Email hello@billingbaba.com if you need a quote with tax shown separately.',
  },
  ...FAQS.slice(0, 3),
];

/* ───────── Comparison ───────── */

export const COMPARE_ROWS: { label: string; bb: boolean | string; cloud: boolean | string; paper: boolean | string }[] = [
  { label: 'Keeps billing with no internet', bb: true, cloud: false, paper: true },
  { label: 'GST invoices with auto CGST / SGST / IGST', bb: true, cloud: true, paper: false },
  { label: 'Syncs across desktop and phone', bb: true, cloud: true, paper: false },
  { label: 'Barcode and keyboard-first POS', bb: true, cloud: 'Varies', paper: false },
  { label: 'Customer-tier pricing and price guard', bb: true, cloud: false, paper: false },
  { label: 'Live receivable and payable ledger', bb: true, cloud: true, paper: 'By hand' },
  { label: 'Return-ready GST reports', bb: true, cloud: true, paper: false },
  { label: 'Your data stays on your device', bb: true, cloud: false, paper: true },
];

/* ───────── Nav ───────── */

export const NAV_LINKS = [
  { label: 'Features', to: '/features', menu: 'features' as const },
  { label: 'Who it’s for', to: '/for/retail', menu: 'industries' as const },
  { label: 'Pricing', to: '/pricing' },
  { label: 'Download', to: '/download', menu: 'download' as const },
  { label: 'Support', to: '/support' },
];
