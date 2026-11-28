import type { AuthSessionResponse } from '../auth/auth.types';

export type BusinessListItem = {
  id: string;
  name: string;
  role: 'owner' | 'manager' | 'staff';
  gstin: string | null;
  phone: string | null;
  email: string | null;
  state_code: string;
  address: string | null;
  owner_name: string | null;
  is_shared: boolean;
  logo_url: string | null;
  scheduled_deletion_at: string | null;
  created_at: string;
};

export type BusinessDetail = BusinessListItem;

export type CreateBusinessResponse = BusinessDetail & {
  auth?: AuthSessionResponse;
};

export type BusinessProfile = {
  id: string;
  name: string;
  owner_name: string | null;
  phone: string | null;
  email: string | null;
  gstin: string | null;
  business_type: string | null;
  business_category: string | null;
  state: string | null;
  pincode: string | null;
  account_books_beginning_date: string | null;
  currency: string;
  address: string | null;
  timezone: string;
  language: string;
  logo_url: string | null;
  signature_url: string | null;
  stamp_url: string | null;
  upi_qr_url: string | null;
  /** UPI VPA for Scan-to-Pay (e.g. merchant@upi) */
  upi_id: string | null;
};

export type CommerceSettings = {
  pricing_tier_labels: Record<string, string>;
  default_invoice_tax_rate: string | null;
};
