import type { z } from 'zod';
import { getDb } from '../../../db/client';
import type { AppConfig } from '../../../config/app_config';
import { AppError } from '../../../shared/errors/app-error';
import { NazdikwalaIntegrationRepository } from './nazdikwala-integration.repository';
import type { chatMessageBodySchema } from './nazdikwala-integration.schemas';
import {
  getNazdikwalaPartner,
  postNazdikwalaPartner,
} from './nazdikwala-outbound-peer.client';
import { peerData, peerError } from './nazdikwala-peer-response';

export type ChatMessageInput = z.infer<typeof chatMessageBodySchema>;

const PARTNER_PATH = '/integrations/billing-baba/partner';

/**
 * Customer chats and shop notifications live in Nazdik Wala. Billing Baba reads
 * and writes them there and keeps no copy of its own.
 */
export class NazdikwalaMessagingService {
  private readonly repo = new NazdikwalaIntegrationRepository(getDb()!);

  constructor(private readonly config: AppConfig) {}

  listConversations(businessId: string) {
    return this.read(businessId, '/conversations');
  }

  getThread(businessId: string, conversationId: string) {
    return this.read(businessId, `/conversations/${conversationId}`);
  }

  sendMessage(
    businessId: string,
    conversationId: string,
    input: ChatMessageInput,
  ) {
    return this.write(
      businessId,
      `/conversations/${conversationId}/messages`,
      input,
    );
  }

  markRead(businessId: string, conversationId: string) {
    return this.write(businessId, `/conversations/${conversationId}/read`, {});
  }

  getMessageImage(businessId: string, conversationId: string, assetId: string) {
    return this.read(
      businessId,
      `/conversations/${conversationId}/media/${assetId}`,
    );
  }

  listNotifications(businessId: string) {
    return this.read(businessId, '/notifications');
  }

  private async read(businessId: string, path: string) {
    const integrationId = await this.requireIntegrationId(businessId);
    const peer = await getNazdikwalaPartner(this.config, {
      integrationId,
      path: `${PARTNER_PATH}${path}`,
    });
    if (!peer.ok) throw peerError(peer);
    return peerData(peer);
  }

  private async write(
    businessId: string,
    path: string,
    body: Record<string, unknown>,
  ) {
    const integrationId = await this.requireIntegrationId(businessId);
    const peer = await postNazdikwalaPartner(this.config, {
      integrationId,
      path: `${PARTNER_PATH}${path}`,
      body: { schema_version: 1, ...body },
    });
    if (!peer.ok) throw peerError(peer);
    return peerData(peer);
  }

  private async requireIntegrationId(businessId: string) {
    const integration = await this.repo.findByBusinessId(businessId);
    if (!integration || integration.status !== 'connected') {
      throw new AppError('INTEGRATION_NOT_CONNECTED', 'Not connected', 409);
    }
    return integration.integrationId;
  }
}
