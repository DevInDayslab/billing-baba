import type { RecycleBinEntityType } from './recycle-bin.constants';

export type RecycleBinItemRecord = {
  entity_type: RecycleBinEntityType;
  entity_id: string;
  label: string;
  /** Finer type, e.g. tax_invoice, purchase_bill, received, repayment. */
  subtype: string | null;
  party_name: string | null;
  amount: string | null;
  transaction_date: string | null;
  deleted_at: string;
  days_remaining: number;
};
