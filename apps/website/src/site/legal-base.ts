/**
 * Shared constants and types for the legal documents.
 *
 * IMPORTANT: the documents are a thorough working draft written for an Indian SaaS
 * business (IT Act 2000, DPDP Act 2023, Consumer Protection Act 2019 and the
 * E-Commerce Rules 2020). Business terms below are defaults the business must confirm,
 * and the full set must be reviewed by a qualified Indian lawyer before launch.
 */
import { SITE } from './data';

export const LEGAL = {
  /** Operating company (registered legal name). */
  entity: 'BLNGB TECHNO PRIVATE LIMITED',
  entityShort: 'BLNGB Techno Pvt Ltd',
  address: 'Plot No. 70, Mohit Complex, Napier Town, Bhawartal Ext., D-No. 1, Bhawartal, Jabalpur, Madhya Pradesh 482001, India',
  gstin: '23AANCB3627L1ZI',
  city: 'Jabalpur',
  state: 'Madhya Pradesh',
  postcode: '482001',
  product: 'Billing Baba',
  version: '1.0',
  effective: '9 November 2026',
  refundWindowDays: 7,
  refundProcessingDays: '7 to 10 business days',
  grievanceAckHours: 48,
  grievanceResolveDays: 15,
  support: SITE.supportEmail,
  sales: SITE.salesEmail,
};

export type Block =
  | string
  | { list: string[] }
  | { table: { head: string[]; rows: string[][] } }
  | { note: string };

export type LegalSection = { id: string; title: string; body: Block[] };

export type LegalDoc = {
  slug: string;
  path: string;
  title: string;
  short: string;
  description: string;
  summary: string[];
  sections: LegalSection[];
};
