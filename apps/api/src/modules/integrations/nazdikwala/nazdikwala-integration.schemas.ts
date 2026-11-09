import { z } from 'zod';

const uuidSchema = z.string().uuid();
const idempotencySchema = z.string().uuid();

export const linkInitiateBodySchema = z.object({
  schema_version: z.literal(1),
  business_id: uuidSchema,
  idempotency_key: idempotencySchema,
});

export const linkAuthorizeBodySchema = z.object({
  schema_version: z.literal(1),
  link_challenge_id: uuidSchema,
  challenge_code: z.string().regex(/^\d{6}$/),
  nazdikwala_vendor_id: uuidSchema,
  idempotency_key: idempotencySchema,
});

export const linkPreviewBodySchema = z
  .object({
    schema_version: z.literal(1),
    link_challenge_id: uuidSchema.optional(),
    challenge_code: z.string().regex(/^\d{6}$/).optional(),
  })
  .refine(
    (data) =>
      Boolean(data.link_challenge_id?.trim()) ||
      Boolean(data.challenge_code?.trim()),
    { message: 'link_challenge_id or challenge_code required' },
  );

export const linkCompleteBodySchema = z.object({
  schema_version: z.literal(1),
  authorization_code: z.string().min(16),
  nazdikwala_vendor_id: uuidSchema,
  integration_id: uuidSchema,
  idempotency_key: idempotencySchema,
});

export const reconnectBodySchema = z.object({
  schema_version: z.literal(1),
  nazdikwala_vendor_id: uuidSchema,
  idempotency_key: idempotencySchema,
});

export const mutateIdempotencyBodySchema = z.object({
  schema_version: z.literal(1),
  idempotency_key: idempotencySchema,
});
