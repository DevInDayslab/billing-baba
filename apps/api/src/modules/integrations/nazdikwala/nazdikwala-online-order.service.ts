import type { z } from 'zod';
import { getDb } from '../../../db/client';
import type { AppConfig } from '../../../config/app_config';
import { AppError } from '../../../shared/errors/app-error';
import { NazdikwalaIntegrationRepository } from './nazdikwala-integration.repository';
import type { onlineOrderActionBodySchema } from './nazdikwala-integration.schemas';
import { emitNazdikwalaInvoiceCreated } from './nazdikwala-event-emitter';
import {
  applyNazdikwalaOrderSnapshot,
  type NazdikwalaOrderSnapshot,
} from './nazdikwala-online-order-snapshot';
import { finalizeOnlineOrderAsSalesDocument } from './nazdikwala-online-order-sales';
import {
  getNazdikwalaPartner,
  postNazdikwalaPartner,
} from './nazdikwala-outbound-peer.client';
import { peerData, peerError } from './nazdikwala-peer-response';

export type OnlineOrderAction = z.infer<typeof onlineOrderActionBodySchema>;

const PARTNER_PATH = '/integrations/billing-baba/partner';
const SNAPSHOT_BATCH_LIMIT = 50;
const SETTLED_NW_STATUSES = new Set([
  'CANCELLED',
  'REJECTED',
  'EXPIRED',
  'DELIVERED',
  'COMPLETED',
]);
const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

type OnlineOrderRow = NonNullable<
  Awaited<ReturnType<NazdikwalaIntegrationRepository['findOnlineOrderById']>>
>;

export class NazdikwalaOnlineOrderService {
  private readonly repo = new NazdikwalaIntegrationRepository(getDb()!);

  constructor(private readonly config: AppConfig) {}

  async list(
    businessId: string,
    status?: string,
    options?: { refresh?: boolean },
  ) {
    const sync = options?.refresh
      ? await this.refreshOpenOrders(businessId)
      : undefined;
    const rows = await this.repo.listOnlineOrders(businessId, status);
    return {
      schema_version: 1,
      data: rows.map((row) => serializeOnlineOrder(row)),
      ...(sync ? { sync } : {}),
    };
  }

  /** One order, re-read from Nazdik Wala when it is reachable. */
  async get(businessId: string, onlineOrderId: string) {
    const row = await this.requireOrder(businessId, onlineOrderId);
    try {
      const fresh = await this.refreshOrder(businessId, row);
      return {
        schema_version: 1,
        data: serializeOnlineOrder(fresh),
        sync: { ok: true },
      };
    } catch (error) {
      if (!(error instanceof AppError)) throw error;
      return {
        schema_version: 1,
        data: serializeOnlineOrder(row),
        sync: { ok: false, message: error.message },
      };
    }
  }

  /**
   * Runs an order action on Nazdik Wala, which owns the order, and stores the
   * state it answers with. Nothing changes locally if Nazdik Wala refuses.
   */
  async runAction(
    businessId: string,
    onlineOrderId: string,
    action: OnlineOrderAction,
  ) {
    const row = await this.requireOrder(businessId, onlineOrderId);
    const integration = await this.requireConnected(businessId);
    const peer = await postNazdikwalaPartner(this.config, {
      integrationId: integration.integrationId,
      path: `${PARTNER_PATH}/orders/${nazdikwalaOrderId(row)}/actions`,
      body: { schema_version: 1, ...action },
    });
    if (!peer.ok) {
      // The order may have moved on (expired, cancelled): show where it is now.
      await this.refreshOrder(businessId, row).catch(() => undefined);
      throw peerError(peer);
    }
    const updated = await applyNazdikwalaOrderSnapshot(this.repo, businessId, {
      ...(peerData(peer) as NazdikwalaOrderSnapshot),
      external_order_id: row.externalOrderId,
    });
    return { schema_version: 1, data: serializeOnlineOrder(updated) };
  }

  /** The `PATCH` contract used by app versions released before order actions. */
  async patch(
    businessId: string,
    accountId: string,
    userId: string | undefined,
    onlineOrderId: string,
    input: {
      status?: 'accepted' | 'rejected';
      finalize?: boolean;
      to_status?: 'PACKING' | 'OUT_FOR_DELIVERY' | 'DELIVERED';
      assign_platform_delivery?: boolean;
    },
  ) {
    if (input.status === 'accepted' || input.status === 'rejected') {
      await this.runAction(businessId, onlineOrderId, {
        action: input.status === 'accepted' ? 'accept' : 'reject',
      });
      return { schema_version: 1, status: input.status };
    }

    if (input.finalize) {
      return this.finalize(businessId, accountId, userId, onlineOrderId);
    }

    if (input.to_status && input.assign_platform_delivery) {
      throw new AppError(
        'VALIDATION_ERROR',
        'Provide either to_status or assign_platform_delivery',
        400,
      );
    }
    const action: OnlineOrderAction | null = input.to_status
      ? { action: 'set_status', to_status: input.to_status }
      : input.assign_platform_delivery
        ? { action: 'assign_delivery_partner' }
        : null;
    if (!action) {
      throw new AppError('VALIDATION_ERROR', 'No mutation requested', 400);
    }
    const result = await this.runAction(businessId, onlineOrderId, action);
    return {
      schema_version: 1,
      status: result.data.status,
      order_status: result.data.order_payload.order_status,
    };
  }

  async paymentScreenshot(businessId: string, onlineOrderId: string) {
    const row = await this.requireOrder(businessId, onlineOrderId);
    const integration = await this.requireConnected(businessId);
    const peer = await getNazdikwalaPartner(this.config, {
      integrationId: integration.integrationId,
      path: `${PARTNER_PATH}/orders/${nazdikwalaOrderId(row)}/payment-screenshot`,
    });
    if (!peer.ok) throw peerError(peer);
    return peerData(peer);
  }

  async deliveryContacts(businessId: string) {
    const integration = await this.requireConnected(businessId);
    const peer = await getNazdikwalaPartner(this.config, {
      integrationId: integration.integrationId,
      path: `${PARTNER_PATH}/delivery-contacts`,
    });
    if (!peer.ok) throw peerError(peer);
    return peerData(peer);
  }

  private async finalize(
    businessId: string,
    accountId: string,
    userId: string | undefined,
    onlineOrderId: string,
  ) {
    let row = await this.requireOrder(businessId, onlineOrderId);
    const integration = await this.requireConnected(businessId);
    // Never bill an order the customer has since cancelled. If Nazdik Wala is
    // unreachable, the stored state is the best information available.
    row = await this.refreshOrder(businessId, row).catch(() => row);

    if (row.salesDocumentId) {
      throw new AppError('VALIDATION_ERROR', 'Order already finalized', 409);
    }
    if (row.status !== 'accepted') {
      throw new AppError(
        'VALIDATION_ERROR',
        'Only accepted orders can be finalized',
        422,
      );
    }

    const orderPayload = row.orderPayload as Record<string, unknown>;
    const lines = (orderPayload.lines ?? []) as Array<Record<string, unknown>>;
    const unmapped = lines.filter(
      (line) => line.mapping_status !== 'ACTIVE' || !line.billing_baba_item_id,
    );
    if (unmapped.length > 0) {
      throw new AppError(
        'UNMAPPED_ORDER_LINE',
        'Order has unmapped lines',
        422,
        { lines: unmapped.map((line) => String(line.line_id ?? '')) },
        false,
      );
    }

    const sale = await finalizeOnlineOrderAsSalesDocument({
      businessId,
      accountId,
      userId,
      externalOrderId: row.externalOrderId,
      orderPayload,
    });
    const salesDocumentId = sale.salesDocumentId;
    const documentNumber =
      sale.documentNumber ??
      `NW-${row.externalOrderId.slice(0, 8).toUpperCase()}`;
    await this.repo.updateOnlineOrder(businessId, onlineOrderId, {
      status: 'completed',
      salesDocumentId,
    });
    void emitNazdikwalaInvoiceCreated(this.config, {
      integrationId: integration.integrationId,
      nazdikwalaOrderId: nazdikwalaOrderId(row),
      onlineOrderId: row.id,
      salesDocumentId,
      documentNumber,
    });
    return {
      schema_version: 1,
      status: 'completed',
      sales_document_id: salesDocumentId,
      document_number: documentNumber,
    };
  }

  /** Pulls the current state of unfinished orders, in case an update was missed. */
  private async refreshOpenOrders(businessId: string) {
    const integration = await this.repo.findByBusinessId(businessId);
    if (!integration || integration.status !== 'connected') {
      return { ok: false, message: 'Nazdik Wala is not connected' };
    }
    const rows = await this.repo.listOnlineOrders(businessId);
    const open = rows
      .filter(
        (row) =>
          (row.status === 'pending' || row.status === 'accepted') &&
          !SETTLED_NW_STATUSES.has(
            String(
              (row.orderPayload as Record<string, unknown>).order_status ?? '',
            ),
          ) &&
          UUID_PATTERN.test(nazdikwalaOrderId(row)),
      )
      .slice(0, SNAPSHOT_BATCH_LIMIT);
    if (open.length === 0) return { ok: true };

    const peer = await postNazdikwalaPartner(this.config, {
      integrationId: integration.integrationId,
      path: `${PARTNER_PATH}/order-snapshots`,
      body: { schema_version: 1, order_ids: open.map(nazdikwalaOrderId) },
    });
    if (!peer.ok) return { ok: false, message: peerError(peer).message };

    const snapshots = (peerData(peer).orders ??
      []) as NazdikwalaOrderSnapshot[];
    for (const snapshot of snapshots) {
      const row = open.find(
        (candidate) =>
          nazdikwalaOrderId(candidate) === snapshot.external_order_id,
      );
      if (!row) continue;
      await applyNazdikwalaOrderSnapshot(this.repo, businessId, {
        ...snapshot,
        external_order_id: row.externalOrderId,
      });
    }
    return { ok: true };
  }

  private async refreshOrder(businessId: string, row: OnlineOrderRow) {
    const integration = await this.requireConnected(businessId);
    const peer = await getNazdikwalaPartner(this.config, {
      integrationId: integration.integrationId,
      path: `${PARTNER_PATH}/orders/${nazdikwalaOrderId(row)}`,
    });
    if (!peer.ok) throw peerError(peer);
    return applyNazdikwalaOrderSnapshot(this.repo, businessId, {
      ...(peerData(peer) as NazdikwalaOrderSnapshot),
      external_order_id: row.externalOrderId,
    });
  }

  private async requireOrder(businessId: string, onlineOrderId: string) {
    const row = await this.repo.findOnlineOrderById(businessId, onlineOrderId);
    if (!row) {
      throw new AppError('NOT_FOUND', 'Online order not found', 404);
    }
    return row;
  }

  private async requireConnected(businessId: string) {
    const integration = await this.repo.findByBusinessId(businessId);
    if (!integration || integration.status !== 'connected') {
      throw new AppError('INTEGRATION_NOT_CONNECTED', 'Not connected', 409);
    }
    return integration;
  }
}

function nazdikwalaOrderId(row: {
  externalOrderId: string;
  orderPayload: unknown;
}): string {
  const payload = row.orderPayload as Record<string, unknown>;
  return String(payload.nazdikwala_order_id ?? row.externalOrderId);
}

function serializeOnlineOrder(row: {
  id: string;
  externalOrderId: string;
  status: string;
  totalAmount: string;
  receivedAt: Date;
  orderPayload: unknown;
}) {
  return {
    id: row.id,
    external_order_id: row.externalOrderId,
    status: row.status,
    total_amount: row.totalAmount,
    received_at: row.receivedAt.toISOString(),
    order_payload: row.orderPayload as Record<string, unknown>,
  };
}
