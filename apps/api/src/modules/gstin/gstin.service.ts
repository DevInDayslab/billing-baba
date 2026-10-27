import type { FastifyBaseLogger } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { AppError } from '../../shared/errors/app-error';
import {
  isValid,
  normalize,
  validationError,
} from '../../shared/utils/gstin-validator';
import type { GstinVerificationResponseDto } from './gstin.dto';
import {
  type GstinVerificationProvider,
  GstVerifyProvider,
} from './gstverify.provider';

export class GstinService {
  constructor(
    private readonly config: AppConfig,
    private readonly provider: GstinVerificationProvider = new GstVerifyProvider(),
  ) {}

  async verifyGSTIN(
    gstin: string,
    logger?: FastifyBaseLogger,
  ): Promise<GstinVerificationResponseDto> {
    const normalized = normalize(gstin);
    const error = validationError(gstin);
    if (!isValid(gstin)) {
      throw new AppError('VALIDATION_ERROR', error ?? 'Invalid GSTIN', 400, {
        gstin: [error ?? 'Invalid GSTIN'],
      });
    }

    const apiKey = this.config.gstverifyApiKey?.trim() ?? '';
    if (!apiKey) {
      throw new AppError(
        'GST_VERIFY_NOT_CONFIGURED',
        'GST verification is temporarily unavailable.',
        503,
      );
    }

    const start = Date.now();
    try {
      const result = await this.provider.verify(normalized, apiKey);
      logger?.info({
        gstin: normalized,
        providerStatus: 'success',
        responseTimeMs: Date.now() - start,
        cached: result.cached,
      });
      return result;
    } catch (err) {
      if (err instanceof AppError) {
        logger?.info({
          gstin: normalized,
          providerStatus: err.statusCode,
          responseTimeMs: Date.now() - start,
        });
      }

      throw err;
    }
  }
}
