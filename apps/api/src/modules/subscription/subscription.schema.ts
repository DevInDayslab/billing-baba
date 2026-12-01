import { z } from 'zod';

export const createOrderBodySchema = z.object({
  planId: z.string().uuid(),
  couponCode: z.string().trim().min(1).max(40).optional(),
});

export const validateCouponBodySchema = z.object({
  planId: z.string().uuid(),
  code: z.string().trim().min(1).max(40),
});

export const verifyPaymentBodySchema = z.object({
  paymentUuid: z.string().uuid(),
  razorpayOrderId: z.string().min(1),
  razorpayPaymentId: z.string().min(1),
  razorpaySignature: z.string().min(1),
});
