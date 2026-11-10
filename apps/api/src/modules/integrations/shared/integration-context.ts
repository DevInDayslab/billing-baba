import type { AppConfig } from '../../../config/app_config';
import type { IntegrationConfig } from '../../../config/integration.config';
import { IntegrationErrors } from './integration-errors';

export function requireIntegrationConfig(config: AppConfig): IntegrationConfig {
  if (!config.integration) {
    throw IntegrationErrors.notConfigured();
  }
  return config.integration;
}
