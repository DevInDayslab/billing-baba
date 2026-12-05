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
    challenge_code: z
      .string()
      .regex(/^\d{6}$/)
      .optional(),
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
  nazdikwala_vendor_display_name: z.string().min(1).max(200).optional(),
  nazdikwala_public_shop_id: z
    .string()
    .trim()
    .min(3)
    .max(32)
    .regex(/^NW-[A-Z0-9-]+$/i)
    .optional(),
  nazdikwala_vendor_city: z.string().trim().min(1).max(100).optional(),
  nazdikwala_vendor_state: z.string().trim().min(1).max(100).optional(),
  nazdikwala_vendor_image_url: z.string().trim().min(1).max(2048).optional(),
  nazdikwala_vendor_verified: z.boolean().optional(),
  nazdikwala_business_type: z.string().trim().min(1).max(200).optional(),
  nazdikwala_partner_secret: z.string().min(16).max(256).optional(),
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

export const integrationSettingsPatchSchema = z
  .object({
    schema_version: z.literal(1),
    default_marketplace_pricing_source: z
      .enum(['BILLING_BABA', 'NAZDIKWALA'])
      .optional(),
    order_popups_enabled: z.boolean().optional(),
    idempotency_key: idempotencySchema,
  })
  .refine(
    (data) =>
      data.default_marketplace_pricing_source !== undefined ||
      data.order_popups_enabled !== undefined,
    { message: 'At least one settings field required' },
  );

export const catalogImportCandidatesQuerySchema = z.object({
  cursor: z.string().uuid().optional(),
  limit: z.coerce.number().int().min(1).max(100).optional(),
});

const catalogImportLineSchema = z.object({
  billing_baba_item_id: uuidSchema,
  price_minor: z.number().int().min(0).optional(),
  mrp_minor: z.number().int().min(0).optional(),
  is_available: z.boolean().optional(),
});

export const catalogImportBodySchema = z.object({
  schema_version: z.literal(1),
  idempotency_key: idempotencySchema,
  items: z.array(catalogImportLineSchema).min(1).max(100),
});

export const onlineOrderParamsSchema = z.object({
  onlineOrderId: uuidSchema,
});

export const onlineOrderActionBodySchema = z.discriminatedUnion('action', [
  z.object({ action: z.literal('accept') }),
  z.object({
    action: z.literal('reject'),
    reason: z.string().trim().max(500).optional(),
  }),
  z.object({
    action: z.literal('set_status'),
    to_status: z.enum(['PACKING', 'OUT_FOR_DELIVERY', 'DELIVERED']),
  }),
  z.object({ action: z.literal('assign_delivery_partner') }),
  z.object({
    action: z.literal('assign_rider'),
    rider_name: z.string().trim().min(1).max(100),
    rider_phone: z.string().trim().min(10).max(20),
  }),
  z.object({ action: z.literal('confirm_payment') }),
  z.object({
    action: z.literal('deny_payment'),
    reason: z.string().trim().max(500).optional(),
  }),
  z.object({ action: z.literal('confirm_refund') }),
]);

/** 5 MB of image data once base64 encoded. */
const MAX_CHAT_IMAGE_BASE64 = Math.ceil((5 * 1024 * 1024) / 3) * 4;

export const chatConversationParamsSchema = z.object({
  conversationId: uuidSchema,
});

export const chatImageParamsSchema = z.object({
  conversationId: uuidSchema,
  assetId: uuidSchema,
});

export const chatMessageBodySchema = z
  .object({
    body: z.string().trim().max(2000).optional(),
    image: z
      .object({
        content_type: z.enum(['image/jpeg', 'image/png', 'image/webp']),
        content_base64: z.string().min(1).max(MAX_CHAT_IMAGE_BASE64),
      })
      .optional(),
  })
  .refine((data) => Boolean(data.body) || Boolean(data.image), {
    message: 'body or image is required',
  });
