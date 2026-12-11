import type { FastifyReply, FastifyRequest } from 'fastify';
import { ZodError } from 'zod';
import type { AppConfig } from '../../config/app_config';
import { AppError } from '../../shared/errors/app-error';
import { sendData } from '../../shared/http/response';
import type { ApiDataResponse } from '../../shared/types';
import {
  AccountDeletionService,
  type AccountDeletionStatus,
} from './account-deletion.service';
import {
  accountDeletionVerificationSchema,
  deviceTrustLoginBodySchema,
  loginBodySchema,
  logoutBodySchema,
  refreshBodySchema,
  reviewLoginBodySchema,
  reviewLoginCheckBodySchema,
  updateAccountContactBodySchema,
} from './auth.schema';
import { AuthService } from './auth.service';
import type {
  AccountProfileResponse,
  AuthSessionResponse,
  JwtAccessPayload,
  MeResponse,
} from './auth.types';

function formatZodError(error: ZodError): Record<string, string[]> {
  const errors: Record<string, string[]> = {};
  for (const issue of error.issues) {
    const path = issue.path.join('.') || 'body';
    errors[path] = errors[path] ?? [];
    errors[path].push(issue.message);
  }
  return errors;
}

function parseDeletionVerification(body: unknown) {
  const parsed = accountDeletionVerificationSchema.safeParse(body ?? {});
  if (!parsed.success) {
    throw new AppError(
      'OTP_REQUIRED',
      'Verify your mobile number with an OTP to continue.',
      400,
      formatZodError(parsed.error),
    );
  }
  return parsed.data;
}

function hasDeletionVerification(body: unknown): boolean {
  if (body == null || typeof body !== 'object') return false;
  const record = body as Record<string, unknown>;
  return record.access_token != null || record.review_otp != null;
}

export function createAuthController(config: AppConfig) {
  return {
    login: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<AuthSessionResponse>> => {
      try {
        const body = loginBodySchema.parse(request.body);
        const service = new AuthService(request.server, config);
        const data = await service.login(body.access_token, {
          phoneHint: body.phone,
          rememberFor30Days: body.remember_for_30_days,
          deviceId: body.device_id,
        });
        return sendData(reply, data);
      } catch (error) {
        if (error instanceof ZodError) {
          throw new AppError(
            'VALIDATION_ERROR',
            'Invalid request body',
            400,
            formatZodError(error),
          );
        }
        throw error;
      }
    },

    loginWithDeviceTrust: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<AuthSessionResponse>> => {
      try {
        const body = deviceTrustLoginBodySchema.parse(request.body);
        const service = new AuthService(request.server, config);
        const data = await service.loginWithDeviceTrust({
          phone: body.phone,
          deviceId: body.device_id,
          deviceTrustToken: body.device_trust_token,
        });
        return sendData(reply, data);
      } catch (error) {
        if (error instanceof ZodError) {
          throw new AppError(
            'VALIDATION_ERROR',
            'Invalid request body',
            400,
            formatZodError(error),
          );
        }
        throw error;
      }
    },

    refresh: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<AuthSessionResponse>> => {
      try {
        const body = refreshBodySchema.parse(request.body);
        const service = new AuthService(request.server, config);
        const data = await service.refresh(
          body.refresh_token,
          body.business_id,
        );
        return sendData(reply, data);
      } catch (error) {
        if (error instanceof ZodError) {
          throw new AppError(
            'VALIDATION_ERROR',
            'Invalid request body',
            400,
            formatZodError(error),
          );
        }
        throw error;
      }
    },

    logout: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<{ message: string }>> => {
      try {
        const body = logoutBodySchema.parse(request.body);
        const service = new AuthService(request.server, config);
        await service.logout(body.refresh_token);
        return sendData(reply, { message: 'Logged out successfully' });
      } catch (error) {
        if (error instanceof ZodError) {
          throw new AppError(
            'VALIDATION_ERROR',
            'Invalid request body',
            400,
            formatZodError(error),
          );
        }
        throw error;
      }
    },

    me: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<MeResponse>> => {
      const payload = request.user as JwtAccessPayload;
      const service = new AuthService(request.server, config);
      const data = await service.getMe(payload);
      return sendData(reply, data);
    },

    /** Schedules deletion after the cooling-off period (OTP required). */
    deleteAccount: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<AccountDeletionStatus>> => {
      const payload = request.user as JwtAccessPayload;
      const verification = parseDeletionVerification(request.body);
      const data = await new AccountDeletionService(config).requestDeletion(
        payload.account_id,
        verification,
      );
      return sendData(reply, data);
    },

    cancelAccountDeletion: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<AccountDeletionStatus>> => {
      const payload = request.user as JwtAccessPayload;
      // A session signed in after the request may cancel without a new OTP.
      const verification = hasDeletionVerification(request.body)
        ? parseDeletionVerification(request.body)
        : null;
      const data = await new AccountDeletionService(config).cancelDeletion(
        payload.account_id,
        verification,
        payload,
      );
      return sendData(reply, data);
    },

    accountDeletionStatus: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<AccountDeletionStatus>> => {
      const payload = request.user as JwtAccessPayload;
      const data = await new AccountDeletionService(config).getStatus(
        payload.account_id,
      );
      return sendData(reply, data);
    },

    updateAccountContact: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<AccountProfileResponse>> => {
      try {
        const payload = request.user as JwtAccessPayload;
        const body = updateAccountContactBodySchema.parse(request.body);
        const service = new AuthService(request.server, config);
        const data = await service.updateAccountContact(payload, body);
        return sendData(reply, data);
      } catch (error) {
        if (error instanceof ZodError) {
          throw new AppError(
            'VALIDATION_ERROR',
            'Invalid request body',
            400,
            formatZodError(error),
          );
        }
        throw error;
      }
    },

    reviewLoginCheck: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<{ reviewer: boolean }>> => {
      const parsed = reviewLoginCheckBodySchema.safeParse(request.body);
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const service = new AuthService(request.server, config);
      return sendData(reply, {
        reviewer: service.isReviewPhone(parsed.data.phone),
      });
    },

    reviewLogin: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<AuthSessionResponse>> => {
      const parsed = reviewLoginBodySchema.safeParse(request.body);
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const service = new AuthService(request.server, config);
      const data = await service.reviewLogin(
        parsed.data.phone,
        parsed.data.otp,
      );
      return sendData(reply, data);
    },

    devLogin: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ): Promise<ApiDataResponse<AuthSessionResponse>> => {
      const service = new AuthService(request.server, config);
      const data = await service.devLogin();
      return sendData(reply, data);
    },
  };
}
