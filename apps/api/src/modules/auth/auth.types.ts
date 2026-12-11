import type { FastifyRequest } from 'fastify';

export type UserRole = 'owner' | 'manager' | 'staff';

export type JwtAccessPayload = {
  account_id: string;
  phone: string;
  user_id?: string;
  business_id?: string;
  role?: UserRole;
  /**
   * When the session's sign-in (or refresh) issued this token, in ms. Tells
   * a sign-in made after an account deletion request from sessions that
   * predate it. Absent from tokens issued by older servers.
   */
  issued_at_ms?: number;
};

export type AccountRecord = {
  id: string;
  phone: string;
  name: string | null;
  email: string | null;
  avatarUrl: string | null;
  avatarMediaAssetId: string | null;
  timezone: string;
  language: string;
  createdAt: Date;
  updatedAt: Date;
};

export type AccountProfileResponse = {
  display_name: string | null;
  phone: string;
  email: string | null;
  avatar_url: string | null;
  timezone: string;
  language: string;
};

export type BusinessMembership = {
  userId: string;
  businessId: string;
  businessName: string;
  role: UserRole;
  gstin: string | null;
};

export type AuthUserResponse = {
  id: string;
  phone: string;
  name: string | null;
  role?: UserRole;
};

export type BusinessSummaryResponse = {
  id: string;
  name: string;
  role: UserRole;
  gstin: string | null;
};

export type AuthSessionResponse = {
  access_token: string;
  refresh_token: string;
  expires_in: number;
  user: AuthUserResponse;
  businesses: BusinessSummaryResponse[];
  /** Present only when remember_for_30_days was true on OTP login. */
  device_trust_token?: string;
  /** ISO 8601 absolute expiry for device trust (30 days from issuance). */
  device_trust_expires_at?: string;
  /**
   * Set when the account is scheduled for deletion. The session can then only
   * cancel the deletion (POST /auth/me/cancel-deletion) or sign out.
   */
  account_deletion?: {
    scheduled_deletion_at: string;
    grace_days: number;
  };
};

export type MeResponse = {
  user: AuthUserResponse;
  businesses: BusinessSummaryResponse[];
  selected_business: BusinessSummaryResponse | null;
  profile: AccountProfileResponse;
  entitlements: AccountEntitlementsResponse;
  /** Server-signed licence for offline use (absent when signing is not configured). */
  licence_token?: string;
};

export type AccountEntitlementsResponse = {
  licensed: boolean;
  plan: string;
  planName: string;
  status: string;
  expiresAt: string | null;
  remainingDays: number | null;
  gstCompanyLimit: number;
  gstCompanyCount: number;
  maxGstCompaniesReached: boolean;
};

export type Msg91VerifyResponse = {
  type: 'success' | 'error';
  message?: string;
  mobile?: string;
  phone?: string;
  identifier?: string;
  [key: string]: unknown;
};

declare module 'fastify' {
  interface FastifyRequest {
    accountId?: string;
    userId?: string;
    businessId?: string;
    role?: UserRole;
    phone?: string;
  }
}

export type AuthenticatedRequest = FastifyRequest & {
  accountId: string;
  phone: string;
  userId?: string;
  businessId?: string;
  role?: UserRole;
};
