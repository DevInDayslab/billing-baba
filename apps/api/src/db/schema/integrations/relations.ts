import { relations } from 'drizzle-orm';
import {
  businessIntegrations,
  integrationAuthorizationCodes,
  integrationLinkChallenges,
  integrationPartnerCredentials,
} from './tables';

export const businessIntegrationsRelations = relations(
  businessIntegrations,
  ({ many }) => ({
    challenges: many(integrationLinkChallenges),
    credentials: many(integrationPartnerCredentials),
    authorizationCodes: many(integrationAuthorizationCodes),
  }),
);

export const integrationLinkChallengesRelations = relations(
  integrationLinkChallenges,
  ({ one }) => ({
    integration: one(businessIntegrations, {
      fields: [integrationLinkChallenges.integrationId],
      references: [businessIntegrations.integrationId],
    }),
  }),
);
