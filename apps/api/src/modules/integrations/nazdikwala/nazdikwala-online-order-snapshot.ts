import type { NazdikwalaIntegrationRepository } from './nazdikwala-integration.repository';

export type NazdikwalaOrderSnapshot = {
  external_order_id: string;
  bb_online_order_status: string;
  order_payload: Record<string, unknown>;
};

export type OnlineOrderStatus =
  | 'pending'
  | 'accepted'
  | 'rejected'
  | 'completed';

export function normalizeBbOrderStatus(status: string): OnlineOrderStatus {
  if (status === 'accepted') return 'accepted';
  if (status === 'rejected') return 'rejected';
  if (status === 'completed') return 'completed';
  return 'pending';
}

/**
 * Webhooks are retried and can arrive after a newer read of the same order.
 * Payloads without `snapshot_at` come from older Nazdik Wala servers and are
 * always applied, as before.
 */
export function isStaleOrderSnapshot(
  stored: unknown,
  incoming: Record<string, unknown>,
): boolean {
  const storedAt = snapshotTime(stored);
  const incomingAt = snapshotTime(incoming);
  return storedAt !== null && incomingAt !== null && incomingAt < storedAt;
}

function snapshotTime(payload: unknown): number | null {
  if (!payload || typeof payload !== 'object') return null;
  const time = Date.parse(
    String((payload as Record<string, unknown>).snapshot_at ?? ''),
  );
  return Number.isNaN(time) ? null : time;
}

type OnlineOrderRow = NonNullable<
  Awaited<ReturnType<NazdikwalaIntegrationRepository['findOnlineOrder']>>
>;

/** Stores Nazdik Wala's view of an order. Its state wins over the local copy. */
export async function applyNazdikwalaOrderSnapshot(
  repo: NazdikwalaIntegrationRepository,
  businessId: string,
  snapshot: NazdikwalaOrderSnapshot,
): Promise<OnlineOrderRow> {
  const existing = await repo.findOnlineOrder(
    businessId,
    snapshot.external_order_id,
  );
  if (
    existing &&
    isStaleOrderSnapshot(existing.orderPayload, snapshot.order_payload)
  ) {
    return existing;
  }

  const totals = (snapshot.order_payload.totals ?? {}) as Record<
    string,
    unknown
  >;
  const stored = await repo.upsertOnlineOrder({
    businessId,
    externalOrderId: snapshot.external_order_id,
    // An order already billed here stays billed, whatever arrives later.
    status: existing?.salesDocumentId
      ? 'completed'
      : normalizeBbOrderStatus(snapshot.bb_online_order_status),
    totalAmount: (Number(totals.total_minor ?? 0) / 100).toFixed(2),
    orderPayload: snapshot.order_payload,
  });
  // Lost an insert race: apply again on top of the row that now exists.
  return stored ?? applyNazdikwalaOrderSnapshot(repo, businessId, snapshot);
}
