/**
 * Creates (or reuses) an owner account for a WhatsApp number, with a paid Pro
 * licence, a demo business and realistic data, so Billing Baba AI can be tested.
 *
 *   bun scripts/seed-ai-test-account.ts +919315735371 "Demo Hardware & General Store"
 *
 * Uses the app's own services, so everything shows up in the Billing Baba app too.
 * Only for test numbers: it grants a licence.
 */
import { eq } from 'drizzle-orm';
import { loadAppConfig } from '../src/config/app_config';
import { getDb } from '../src/db/client';
import { accounts } from '../src/db/schema/identity/tables';
import { createCommercePorts } from '../src/modules/ai-assistant/actions/commerce';
import type { ToolContext } from '../src/modules/ai-assistant/tool-registry';
import { AuthRepository } from '../src/modules/auth/auth.repository';
import {
  resolveIndianTenDigitMobile,
  toAccountPhone,
} from '../src/modules/auth/msg91-widget.service';
import { createBusinessBodySchema } from '../src/modules/business/business.schema';
import { BusinessService } from '../src/modules/business/business.service';
import { IdentityRepository } from '../src/modules/whatsapp/identity.repository';

const phone = process.argv[2] ?? '';
const businessName = process.argv[3] ?? 'Demo Hardware & General Store';
const ten = resolveIndianTenDigitMobile(phone);
if (!ten) throw new Error('Pass an Indian mobile like +919315735371');

const db = getDb();
if (!db) throw new Error('DATABASE_URL missing');
const config = loadAppConfig();
const auth = new AuthRepository(db);
const identity = new IdentityRepository(db);

// 1. Account with an active Pro licence (one year).
let accountId = await identity.findAccountIdByPhone(`+91${ten}`);
if (!accountId) {
  accountId = (await auth.createAccount(toAccountPhone(ten), 'Test Owner')).id;
  console.log('account created');
}
await db
  .update(accounts)
  .set({
    currentPlan: 'pro',
    planStatus: 'active',
    planExpiresAt: new Date(Date.now() + 365 * 86_400_000),
    updatedAt: new Date(),
  })
  .where(eq(accounts.id, accountId));

// 2. Business (skipped when the account already owns one).
let owned = await identity.listOwnedBusinesses(accountId);
let fresh = false;
if (owned.length === 0) {
  const body = createBusinessBodySchema.parse({
    name: businessName,
    owner_name: 'Test Owner',
    business_type: 'Wholesale',
    state: 'Delhi',
    state_code: '07',
    address: 'Shop 12, Main Market, Karol Bagh, New Delhi',
    pincode: '110005',
  });
  await new BusinessService(config).createBusiness(
    accountId,
    toAccountPhone(ten),
    body,
  );
  owned = await identity.listOwnedBusinesses(accountId);
  fresh = true;
  console.log('business created');
}
const business = owned[0];
if (!business) throw new Error('no business');

// 3. Link the WhatsApp number to the account and business.
await identity.activateIdentity(`+91${ten}`, accountId);
await identity.setActiveBusiness(`+91${ten}`, business.id);

if (!fresh && !process.argv.includes('--force-data')) {
  console.log(
    'Business already existed: licence and WhatsApp link refreshed, data not re-seeded (use --force-data to add the demo data).',
  );
  process.exit(0);
}

// 4. Demo data through the same ports the assistant uses.
const ctx: ToolContext = {
  accountId,
  businessId: business.id,
  role: 'owner',
  phoneE164: `+91${ten}`,
};
const ports = createCommercePorts(db);

const customers = [
  ['Rahul Traders', '9000000101'],
  ['Sharma Hardware', '9000000102'],
  ['Mehta Stores', '9000000103'],
  ['Gupta Enterprises', '9000000104'],
  ['Verma Electricals', '9000000105'],
  ['Anita Boutique', '9000000106'],
] as const;
const suppliers = [
  ['Sharma Traders', '9000000201'],
  ['Mehta Supplies', '9000000202'],
  ['Kapoor Wholesale', '9000000203'],
] as const;
const partyId = new Map<string, string>();
async function ensureParty(
  name: string,
  mobile: string,
  partyType: 'customer' | 'supplier',
) {
  const found = (await ports.searchParties(ctx, name)).find(
    (p) => p.name.toLowerCase() === name.toLowerCase(),
  );
  if (found) return found.id;
  return (await ports.createParty(ctx, { name, mobile, partyType })).id;
}
for (const [name, mobile] of customers) {
  partyId.set(name, await ensureParty(name, mobile, 'customer'));
}
for (const [name, mobile] of suppliers) {
  partyId.set(name, await ensureParty(name, mobile, 'supplier'));
}

// name, unit, sale, purchase, opening stock, reorder level
const catalogue = [
  ['Steel Pipe', 'pcs', '500', '400', '120', '20'],
  ['PVC Pipe 1 inch', 'pcs', '180', '140', '200', '40'],
  ['Cement Bag 50kg', 'bag', '420', '350', '80', '25'],
  ['Paint Bucket 20L', 'pcs', '1800', '1450', '6', '10'],
  ['Hammer', 'pcs', '250', '180', '40', '10'],
  ['LED Bulb 9W', 'pcs', '90', '60', '300', '50'],
  ['Copper Wire 90m', 'roll', '1650', '1400', '25', '8'],
  ['Basmati Rice', 'kg', '95', '78', '500', '100'],
  ['Sugar', 'kg', '46', '41', '400', '80'],
  ['Toor Dal', 'kg', '140', '120', '150', '40'],
  ['Mustard Oil', 'litre', '165', '148', '90', '30'],
  ['Wheat Flour Atta 10kg', 'bag', '420', '370', '60', '20'],
] as const;
const itemId = new Map<string, string>();
for (const [
  name,
  unit,
  salePrice,
  purchasePrice,
  openingQuantity,
  reorderLevel,
] of catalogue) {
  itemId.set(
    name,
    (
      await ports.createItem(ctx, {
        name,
        unit,
        salePrice,
        purchasePrice,
        openingQuantity,
        reorderLevel,
        taxRate: '0',
      })
    ).id,
  );
}

async function line(
  name: string,
  qty: string,
  rate?: string,
  purchase = false,
) {
  const item = await ports.getItem(ctx, itemId.get(name) as string);
  if (!item) throw new Error(`item ${name}`);
  return {
    itemId: item.id,
    itemName: item.name,
    quantity: qty,
    unit: item.unit,
    unitPrice: rate ?? (purchase ? item.purchasePrice : item.salePrice),
    taxRate: '0',
  };
}
const sum = (ls: { quantity: string; unitPrice: string }[]) =>
  ls
    .reduce((n, l) => n + Number(l.quantity) * Number(l.unitPrice), 0)
    .toFixed(2);

const sales: [string, [string, string][]][] = [
  [
    'Rahul Traders',
    [
      ['Steel Pipe', '10'],
      ['Cement Bag 50kg', '20'],
    ],
  ],
  [
    'Rahul Traders',
    [
      ['PVC Pipe 1 inch', '30'],
      ['Hammer', '5'],
    ],
  ],
  [
    'Sharma Hardware',
    [
      ['Paint Bucket 20L', '2'],
      ['LED Bulb 9W', '50'],
    ],
  ],
  [
    'Mehta Stores',
    [
      ['Basmati Rice', '50'],
      ['Sugar', '40'],
      ['Toor Dal', '20'],
    ],
  ],
  ['Gupta Enterprises', [['Copper Wire 90m', '3']]],
  [
    'Verma Electricals',
    [
      ['LED Bulb 9W', '100'],
      ['Copper Wire 90m', '2'],
    ],
  ],
  ['Anita Boutique', [['Wheat Flour Atta 10kg', '4']]],
  [
    'Mehta Stores',
    [
      ['Mustard Oil', '15'],
      ['Wheat Flour Atta 10kg', '6'],
    ],
  ],
];
const invoiceIds: { party: string; id: string; total: string }[] = [];
for (const [party, rows] of sales) {
  const lines = [];
  for (const [n, q] of rows) lines.push(await line(n, q));
  const doc = await ports.createDocument(ctx, {
    partyId: partyId.get(party) as string,
    partyName: party,
    partyStateCode: '07',
    documentType: 'bill_of_supply',
    series: 'INV',
    isGstFormal: false,
    lines,
    total: sum(lines),
  });
  invoiceIds.push({ party, id: doc.id, total: doc.total });
}

// One quotation and one challan so those flows have something to show.
const qLines = [
  await line('Steel Pipe', '50'),
  await line('Cement Bag 50kg', '100'),
];
await ports.createDocument(ctx, {
  partyId: partyId.get('Gupta Enterprises') as string,
  partyName: 'Gupta Enterprises',
  partyStateCode: '07',
  documentType: 'estimate',
  series: 'EST',
  isGstFormal: false,
  lines: qLines,
  validityDays: 15,
  total: sum(qLines),
});

const purchases: [string, [string, string][]][] = [
  [
    'Sharma Traders',
    [
      ['Steel Pipe', '100'],
      ['PVC Pipe 1 inch', '150'],
    ],
  ],
  [
    'Mehta Supplies',
    [
      ['Basmati Rice', '300'],
      ['Sugar', '250'],
    ],
  ],
  [
    'Kapoor Wholesale',
    [
      ['LED Bulb 9W', '200'],
      ['Hammer', '30'],
    ],
  ],
];
for (const [party, rows] of purchases) {
  const lines = [];
  for (const [n, q] of rows) lines.push(await line(n, q, undefined, true));
  await ports.createPurchaseBill(ctx, {
    partyId: partyId.get(party) as string,
    partyName: party,
    partyStateCode: '07',
    isGstFormal: false,
    lines,
    total: sum(lines),
  });
}

// Payments: Rahul paid his first invoice in full (UPI), Mehta paid part (cash).
const first = invoiceIds[0];
if (first) {
  await ports.recordPayment(ctx, {
    direction: 'received',
    partyId: partyId.get('Rahul Traders') as string,
    partyName: 'Rahul Traders',
    amount: Number(first.total).toFixed(2),
    mode: 'upi',
    allocations: [
      {
        documentId: first.id,
        number: 'first invoice',
        amount: Number(first.total).toFixed(2),
      },
    ],
  });
}
console.log(
  `Done. Owner ${business.name} linked to +91${ten}. Parties ${partyId.size}, items ${itemId.size}, invoices ${invoiceIds.length}.`,
);
process.exit(0);
