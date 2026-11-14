import { randomUUID } from 'node:crypto';
import { and, eq } from 'drizzle-orm';
import { getDb } from '../../../db/client';
import type { AppConfig } from '../../../config/app_config';
import { items } from '../../../db/schema/inventory/tables';
import { postNazdikwalaPartnerWebhook } from './nazdikwala-outbound-peer.client';
import { NazdikwalaIntegrationRepository } from './nazdikwala-integration.repository';
import { computeItemAvailableToSell } from './nazdikwala-item-availability';

export async function emitNazdikwalaAvailability(
  config: AppConfig,
  input: { integrationId: string; businessId: string; itemId: string },
): Promise<void> {
  if (!config.integration?.nazdikwalaApiBaseUrl) {
    return;
  }

  const availability = await computeItemAvailableToSell(
    input.businessId,
    input.itemId,
  );
  if (!availability) {
    return;
  }

  const body = {
    schema_version: 1,
    event_id: randomUUID(),
    event_type: 'sync.inventory.availability',
    integration_id: input.integrationId,
    occurred_at: new Date().toISOString(),
    origin_system: 'BILLING_BABA',
    origin_revision: String(Math.floor(Date.now() / 1000)),
    data: {
      billing_baba_item_id: input.itemId,
      available_to_sell_quantity: availability.available_to_sell_quantity,
      base_unit: availability.base_unit,
      computed_at: availability.computed_at,
    },
  };

  await postNazdikwalaPartnerWebhook(config, {
    integrationId: input.integrationId,
    path: '/webhooks/billing-baba',
    body,
  });
}

export async function emitNazdikwalaProductPrice(
  config: AppConfig | undefined,
  input: {
    businessId: string;
    itemId: string;
    salePrice: string;
  },
): Promise<void> {
  if (!config?.integration?.nazdikwalaApiBaseUrl) {
    return;
  }
  const db = getDb();
  if (!db) {
    return;
  }

  const integration = await new NazdikwalaIntegrationRepository(db).findByBusinessId(
    input.businessId,
  );
  if (!integration || integration.status !== 'connected') {
    return;
  }

  const revision = String(Math.floor(Date.now() / 1000));
  const body = {
    schema_version: 1,
    event_id: randomUUID(),
    event_type: 'sync.product_item.updated',
    integration_id: integration.integrationId,
    occurred_at: new Date().toISOString(),
    origin_system: 'BILLING_BABA',
    origin_entity_id: input.itemId,
    origin_revision: revision,
    data: {
      entity_type: 'PRODUCT_ITEM',
      billing_baba_item_id: input.itemId,
      change_kind: 'PRICE_SYNC',
      fields: {
        bb_sale_price: {
          value: input.salePrice,
          op: 'set',
          authority: 'BILLING_BABA',
          applies_to_listing: true,
        },
      },
    },
  };

  await postNazdikwalaPartnerWebhook(config, {
    integrationId: integration.integrationId,
    path: '/webhooks/billing-baba',
    body,
  });
}

export async function emitNazdikwalaProductItemUpsert(
  config: AppConfig | undefined,
  input: {
    businessId: string;
    itemId: string;
    salePrice: string;
    changeKind: 'PRICE_SYNC' | 'CATALOG_SYNC';
  },
): Promise<void> {
  if (!config?.integration?.nazdikwalaApiBaseUrl) {
    return;
  }
  const db = getDb();
  if (!db) {
    return;
  }

  const integration = await new NazdikwalaIntegrationRepository(db).findByBusinessId(
    input.businessId,
  );
  if (!integration || integration.status !== 'connected') {
    return;
  }

  const [item] = await db
    .select({
      barcode: items.barcode,
      shortName: items.shortName,
      name: items.name,
      baseUnit: items.baseUnit,
    })
    .from(items)
    .where(and(eq(items.id, input.itemId), eq(items.businessId, input.businessId)))
    .limit(1);
  if (!item) {
    return;
  }

  const revision = String(Math.floor(Date.now() / 1000));
  const body = {
    schema_version: 1,
    event_id: randomUUID(),
    event_type:
      input.changeKind === 'CATALOG_SYNC'
        ? 'sync.product_item.created'
        : 'sync.product_item.updated',
    integration_id: integration.integrationId,
    occurred_at: new Date().toISOString(),
    origin_system: 'BILLING_BABA',
    origin_entity_id: input.itemId,
    origin_revision: revision,
    data: {
      entity_type: 'PRODUCT_ITEM',
      billing_baba_item_id: input.itemId,
      change_kind: input.changeKind,
      fields: {
        bb_sale_price: {
          value: input.salePrice,
          op: 'set',
          authority: 'BILLING_BABA',
          applies_to_listing: true,
        },
        barcode: { value: item.barcode, op: 'set' },
        sku: { value: item.shortName ?? input.itemId, op: 'set' },
        name: { value: item.name, op: 'set' },
        base_unit: { value: item.baseUnit, op: 'set' },
      },
    },
  };

  await postNazdikwalaPartnerWebhook(config, {
    integrationId: integration.integrationId,
    path: '/webhooks/billing-baba',
    body,
  });
}

export async function emitNazdikwalaOrderStatus(
  config: AppConfig,
  input: {
    integrationId: string;
    nazdikwalaOrderId: string;
    status: 'accepted' | 'rejected';
  },
): Promise<void> {
  const body = {
    schema_version: 1,
    event_id: randomUUID(),
    event_type: 'billing_baba.online_order.status_updated',
    integration_id: input.integrationId,
    occurred_at: new Date().toISOString(),
    data: {
      nazdikwala_order_id: input.nazdikwalaOrderId,
      status: input.status,
    },
  };
  await postNazdikwalaPartnerWebhook(config, {
    integrationId: input.integrationId,
    path: '/webhooks/billing-baba/orders',
    body,
  });
}

export async function emitNazdikwalaInvoiceCreated(
  config: AppConfig,
  input: {
    integrationId: string;
    nazdikwalaOrderId: string;
    onlineOrderId: string;
    salesDocumentId: string;
    documentNumber: string;
  },
): Promise<void> {
  const body = {
    schema_version: 1,
    event_id: randomUUID(),
    event_type: 'sync.invoice.created',
    integration_id: input.integrationId,
    occurred_at: new Date().toISOString(),
    data: {
      nazdikwala_order_id: input.nazdikwalaOrderId,
      online_order_id: input.onlineOrderId,
      billing_baba_sales_document_id: input.salesDocumentId,
      document_number: input.documentNumber,
      invoice_status: 'finalized',
    },
  };
  await postNazdikwalaPartnerWebhook(config, {
    integrationId: input.integrationId,
    path: '/webhooks/billing-baba/orders',
    body,
  });
}