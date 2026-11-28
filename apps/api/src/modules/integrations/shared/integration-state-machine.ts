import { IntegrationErrors } from './integration-errors';

export type IntegrationStatus = 'pending' | 'connected' | 'disconnected';

export function assertTransition(
  current: IntegrationStatus,
  next: IntegrationStatus,
): void {
  if (current === next) {
    return;
  }
  const allowed: Record<IntegrationStatus, IntegrationStatus[]> = {
    pending: ['connected', 'disconnected'],
    connected: ['disconnected'],
    disconnected: ['connected'],
  };
  if (!allowed[current].includes(next)) {
    throw IntegrationErrors.invalidState(
      `Cannot transition from ${current} to ${next}`,
    );
  }
}
