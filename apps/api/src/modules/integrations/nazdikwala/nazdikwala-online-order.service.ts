import { getDb } from '../../../db/client';
import type { AppConfig } from '../../../config/app_config';
import { AppError } from '../../../shared/errors/app-error';
import { NazdikwalaIntegrationRepository } from './nazdikwala-integration.repository';
import {
  emitNazdikwalaInvoiceCreated,
  emitNazdikwalaOrderStatus,
} from './nazdikwala-event-emitter';
import { finalizeOnlineOrderAsSalesDocument } from './nazdikwala-online-order-sales';

export class NazdikwalaOnlineOrderService {
  private readonly repo = new NazdikwalaIntegrationRepository(getDb()!);

  constructor(private readonly config: AppConfig) {}

  async list(businessId: string, status?: string) {
    const rows = await this.repo.listOnlineOrders(businessId, status);
    return {
      schema_version: 1,
      data: rows.map((row) => serializeOnlineOrder(row)),
    };
  }

  async patch(
    businessId: string,
    accountId: string,
    userId: string | undefined,
    onlineOrderId: string,
    input: {
      status?: 'accepted' | 'rejected';
      finalize?: boolean;
    },
  ) {
    const row = await this.repo.findOnlineOrderById(businessId, onlineOrderId);
    if (!row) {
      throw new AppError('NOT_FOUND', 'Online order not found', 404);
    }

    const integration = await this.repo.findByBusinessId(businessId);
    if (!integration || integration.status !== 'connected') {
      throw new AppError('INTEGRATION_NOT_CONNECTED', 'Not connected', 409);
    }

    const orderPayload = row.orderPayload as Record<string, unknown>;
    const nazdikwalaOrderId = String(
      orderPayload.nazdikwala_order_id ?? row.externalOrderId,
    );

    if (input.status === 'accepted') {
      await this.repo.updateOnlineOrder(businessId, onlineOrderId, {
        status: 'accepted',
      });
      void emitNazdikwalaOrderStatus(this.config, {
        integrationId: integration.integrationId,
        nazdikwalaOrderId,
        status: 'accepted',
      });
      return { schema_version: 1, status: 'accepted' };
    }

    if (input.status === 'rejected') {
      await this.repo.updateOnlineOrder(businessId, onlineOrderId, {
        status: 'rejected',
      });
      void emitNazdikwalaOrderStatus(this.config, {
        integrationId: integration.integrationId,
        nazdikwalaOrderId,
        status: 'rejected',
      });
      return { schema_version: 1, status: 'rejected' };
    }

    if (input.finalize) {
      if (row.status !== 'accepted') {
        throw new AppError(
          'VALIDATION_ERROR',
          'Only accepted orders can be finalized',
          422,
        );
      }
      if (row.salesDocumentId) {
        throw new AppError(
          'VALIDATION_ERROR',
          'Order already finalized',
          409,
        );
      }

      const lines = (orderPayload.lines ?? []) as Array<Record<string, unknown>>;
      const unmapped = lines.filter(
        (line) =>
          line.mapping_status !== 'ACTIVE' || !line.billing_baba_item_id,
      );
      if (unmapped.length > 0) {
        throw new AppError(
          'UNMAPPED_ORDER_LINE',
          'Order has unmapped lines',
          422,
          {
            lines: unmapped.map((line) => String(line.line_id ?? '')),
          },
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
        nazdikwalaOrderId,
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

    throw new AppError('VALIDATION_ERROR', 'No mutation requested', 400);
  }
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
    order_payload: row.orderPayload,
  };
}