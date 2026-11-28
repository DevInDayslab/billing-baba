/** Aggregates the legal documents. Content lives in ./legal-docs/*. */
import { LEGAL, type LegalDoc } from './legal-base';
import { acceptableUse } from './legal-docs/acceptable-use';
import { cookies } from './legal-docs/cookies';
import { dpa } from './legal-docs/dpa';
import { grievance } from './legal-docs/grievance';
import { privacy } from './legal-docs/privacy';
import { refund } from './legal-docs/refund';
import { terms } from './legal-docs/terms';

export { LEGAL };
export type { Block, LegalDoc, LegalSection } from './legal-base';

export const LEGAL_DOCS: LegalDoc[] = [terms, privacy, refund, cookies, acceptableUse, dpa, grievance];

export const legalDocBySlug = (slug?: string) => LEGAL_DOCS.find((d) => d.slug === slug);
