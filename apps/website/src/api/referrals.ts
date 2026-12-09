import { useQuery } from '@tanstack/react-query';
import { apiFetch } from './client';

export type ReferralCheck = { valid: boolean; code: string };

/** Public check used by /r/:code; reveals nothing about who owns the code. */
export function useReferralCheck(code: string, enabled: boolean) {
  return useQuery({
    queryKey: ['referral-check', code],
    enabled,
    retry: 1,
    staleTime: 5 * 60_000,
    queryFn: () =>
      apiFetch<ReferralCheck>(`/check?code=${encodeURIComponent(code)}`, { basePath: '/referrals' }),
  });
}
