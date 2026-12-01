import { z } from 'zod';
import type { ToolDefinition } from './tool-registry';

export type KnowledgeEntry = {
  title: string;
  /** Extra search words, including Hinglish. */
  keywords: string;
  text: string;
};

/**
 * Product help and accounting glossary. Plans and prices are deliberately NOT
 * written here: they change, so answers point to Plans & Pricing in the app.
 */
export const KNOWLEDGE: KnowledgeEntry[] = [
  {
    title: 'Sales challan (delivery challan)',
    keywords: 'challan delivery dispatch goods maal saman bheja',
    text: 'A delivery (sales) challan is a document sent with goods when they are dispatched, before or without billing. It lists the items and quantities. Stock is reduced, but no money is owed yet. It can later be converted into a tax invoice.',
  },
  {
    title: 'Quotation vs invoice',
    keywords: 'quotation estimate quote invoice difference bill farak',
    text: 'A quotation (estimate) is an offer of items and prices; it does not affect stock or accounts. An invoice is the final bill: it reduces stock and creates an amount receivable from the customer. A quotation can be converted into an invoice once the customer agrees.',
  },
  {
    title: 'Tax invoice vs bill of supply',
    keywords: 'tax invoice bill of supply gst non-gst',
    text: 'A tax invoice shows GST (CGST+SGST within the state, IGST across states) and is for GST-registered sales. A bill of supply is used when no GST is charged, for example exempt goods or businesses not registered under GST.',
  },
  {
    title: 'CGST, SGST and IGST',
    keywords: 'cgst sgst igst gst tax kar',
    text: 'For a sale within the same state, GST is split equally into CGST (central) and SGST (state). For a sale to another state, a single IGST is charged. Billing Baba picks the right one from the party state and your business state.',
  },
  {
    title: 'GSTIN and HSN code',
    keywords: 'gstin hsn sac code number registration',
    text: 'GSTIN is the 15-character GST registration number of a business. HSN (goods) or SAC (services) is a code that classifies an item for GST. You can add the GSTIN on a party and the HSN on an item in Billing Baba.',
  },
  {
    title: 'Credit note and sales return',
    keywords: 'credit note return sales return refund wapsi',
    text: 'A credit note (sales return) reduces what a customer owes when goods are returned or a bill is reduced. It adds the returned stock back and lowers the receivable.',
  },
  {
    title: 'Outstanding, receivable and payable',
    keywords: 'outstanding receivable payable pending udhaar baki balance',
    text: 'Receivable is the money customers still owe you; payable is the money you still owe suppliers. Outstanding is the pending balance on a bill or party.',
  },
  {
    title: 'Party ledger',
    keywords: 'ledger statement party account khata',
    text: 'A party ledger lists every bill, payment and return with one party in date order, with a running balance. In Billing Baba open Parties, select the party and view the statement.',
  },
  {
    title: 'How to add a party',
    keywords: 'add party customer supplier create new',
    text: 'Open Parties, tap Add Party, enter the name and mobile number (required), optionally the GSTIN and address, then Save. You can also ask me here to add a party; I will show you the details to confirm first.',
  },
  {
    title: 'How to create a purchase bill',
    keywords: 'purchase bill supplier create add kharid',
    text: 'Open Purchases, choose Add Purchase Bill, pick the supplier, add the items with quantity and rate, then Save. Stock increases and the amount becomes payable to the supplier.',
  },
  {
    title: 'How to renew or buy a licence',
    keywords: 'renew licence license plan subscription buy expiry payment',
    text: 'Open Settings, then Plans & Pricing, choose a plan and pay online. The new period is added to your current expiry. If a coupon or referral code applies, enter it at checkout.',
  },
  {
    title: 'Backup and restore',
    keywords: 'backup restore data export safe',
    text: 'Open Settings, then Backup & Restore to save a backup file of your business data and to restore it later. Keep backups somewhere safe, such as your computer or cloud storage.',
  },
];

function tokens(value: string): string[] {
  return value
    .toLowerCase()
    .split(/[^a-z0-9ऀ-ॿ]+/)
    .filter((t) => t.length > 2);
}

export function searchKnowledge(
  query: string,
  entries: KnowledgeEntry[] = KNOWLEDGE,
  limit = 3,
): KnowledgeEntry[] {
  const words = new Set(tokens(query));
  if (words.size === 0) return [];
  return entries
    .map((entry) => {
      const title = new Set(tokens(entry.title));
      const keys = new Set(tokens(entry.keywords));
      const body = new Set(tokens(entry.text));
      let score = 0;
      for (const w of words) {
        if (title.has(w)) score += 3;
        if (keys.has(w)) score += 3;
        if (body.has(w)) score += 1;
      }
      return { entry, score };
    })
    .filter((x) => x.score > 0)
    .sort((a, b) => b.score - a.score)
    .slice(0, limit)
    .map((x) => x.entry);
}

export const kbSearchTool: ToolDefinition = {
  name: 'kb_search',
  description:
    'Search Billing Baba help articles and the accounting glossary (how to use the software, renewing a licence, challan, GST terms).',
  kind: 'read',
  input: z.object({ query: z.string().min(2).max(200) }).strict(),
  run: async (_ctx, args) => {
    const { query } = args as { query: string };
    const hits = searchKnowledge(query);
    return {
      articles: hits.map((h) => ({ title: h.title, text: h.text })),
      note: hits.length ? undefined : 'No article found. Say you do not know.',
    };
  },
};
