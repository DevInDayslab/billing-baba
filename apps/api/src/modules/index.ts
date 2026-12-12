import type { FastifyInstance } from 'fastify';
import type { AppConfig } from '../config/app_config';
import { registerLicenseEnforcementHook } from '../plugins/license-enforcement.plugin';
import { createAccountingModule } from './accounting';
import { createAdminModule } from './admin';
import { createAuthModule } from './auth';
import { businessModule, businessProfileModule } from './business';
import { createCollaborationModule } from './collaboration';
import { crmModule } from './crm';
import { dashboardModule } from './dashboard';
import { documentAttachmentsModule } from './document-attachments';
import { createDriveRoutes } from './drive/drive.routes';
import { excelExportModule } from './excel-export/excel-export.routes';
import {
  generatedDocumentsModule,
  publicGeneratedDocumentsModule,
} from './generated-documents';
import { gstReportsModule } from './gst-reports';
import { gstinModule } from './gstin';
import { createHealthModule } from './health';
import { hiddenLedgerModule } from './hidden-ledger';
import { createIntegrationsModule } from './integrations';
import { createNazdikwalaWebhooksRoutes } from './integrations/webhooks/nazdikwala-webhooks.routes';
import { inventoryModule } from './inventory';
import {
  createPartyReminderRoutes,
  createPublicInvoiceRoutes,
} from './invoice-share';
import { jobWorkModule } from './job-work';
import { loansModule } from './loans';
import { createNotificationsModule } from './notifications/notifications.routes';
import { otherIncomeModule } from './other-income';
import { partiesModule } from './parties';
import { createPaymentGatewayModule } from './payment-gateway';
import { purchasesModule } from './purchases';
import { recycleBinModule } from './recycle-bin';
import { referralRoutes } from './referrals';
import { reportsModule } from './reports';
import { createSalesModule } from './sales';
import { settingsModule } from './settings';
import { createStorageModule } from './storage';
import { createSubscriptionModule } from './subscription';
import { syncModule } from './sync';
import { tallyExportModule } from './tally-export/tally-export.routes';
import { taxReportingModule } from './tax-reporting';
import { createTodoRoutes } from './todos/todo.routes';
import { createWhatsAppModule } from './whatsapp';
import { createWhatsAppLinkRoutes } from './whatsapp/link.routes';

export async function registerModules(
  app: FastifyInstance,
  config: AppConfig,
): Promise<void> {
  await app.register(
    async (api) => {
      registerLicenseEnforcementHook(api, config);
      await api.register(createHealthModule(config));
      await api.register(createAdminModule(config), { prefix: '/admin' });
      await api.register(createAuthModule(config), { prefix: '/auth' });
      await api.register(businessModule(config), { prefix: '/businesses' });
      await api.register(businessProfileModule(config), {
        prefix: '/business',
      });
      await api.register(partiesModule(config), { prefix: '/parties' });
      await api.register(createPartyReminderRoutes(config), {
        prefix: '/parties',
      });
      await api.register(crmModule, { prefix: '/crm' });
      await api.register(inventoryModule(config), { prefix: '/inventory' });
      await api.register(createSalesModule(config), { prefix: '/sales' });
      await api.register(jobWorkModule, { prefix: '/job-work' });
      await api.register(purchasesModule, { prefix: '/purchases' });
      await api.register(otherIncomeModule, { prefix: '/other-income' });
      await api.register(loansModule, { prefix: '/loans' });
      await api.register(createAccountingModule(config), {
        prefix: '/accounting',
      });
      await api.register(hiddenLedgerModule, { prefix: '/hidden-ledger' });
      await api.register(dashboardModule, { prefix: '/dashboard' });
      await api.register(reportsModule, { prefix: '/reports' });
      await api.register(gstReportsModule, { prefix: '/reports/gst' });
      await api.register(taxReportingModule, { prefix: '/reports/tax' });
      await api.register(excelExportModule, { prefix: '/exports/sheets' });
      await api.register(tallyExportModule, { prefix: '/exports/tally' });
      await api.register(settingsModule, { prefix: '/settings' });
      await api.register(createStorageModule(config), { prefix: '/storage' });
      await api.register(createDriveRoutes(config), { prefix: '/drive' });
      await api.register(documentAttachmentsModule(config), {
        prefix: '/document-attachments',
      });
      await api.register(generatedDocumentsModule(config), {
        prefix: '/generated-documents',
      });
      await api.register(syncModule, { prefix: '/sync' });
      await api.register(createCollaborationModule(config), {
        prefix: '/collaboration',
      });
      await api.register(createPublicInvoiceRoutes(config), {
        prefix: '/public/invoices',
      });
      await api.register(publicGeneratedDocumentsModule(config), {
        prefix: '/public/generated-documents',
      });
      await api.register(createNotificationsModule(config), {
        prefix: '/notifications',
      });
      await api.register(createTodoRoutes(), { prefix: '/todos' });
      await api.register(createSubscriptionModule(config), {
        prefix: '/subscription',
      });
      await api.register(referralRoutes, { prefix: '/referrals' });
      await api.register(createPaymentGatewayModule(config), {
        prefix: '/payments',
      });
      await api.register(gstinModule(config), { prefix: '/gstin' });
      await api.register(recycleBinModule, { prefix: '/recycle-bin' });
      await api.register(createIntegrationsModule(config), {
        prefix: '/integrations',
      });
      await api.register(createNazdikwalaWebhooksRoutes(config), {
        prefix: '/webhooks/nazdikwala',
      });
      const whatsAppModule = createWhatsAppModule(config);
      if (whatsAppModule) {
        await api.register(whatsAppModule, { prefix: '/webhooks/whatsapp' });
        await api.register(createWhatsAppLinkRoutes(config), {
          prefix: '/whatsapp',
        });
      }
    },
    { prefix: config.apiPrefix },
  );
}
