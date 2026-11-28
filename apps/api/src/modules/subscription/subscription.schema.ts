import { z } from 'zod';

export const createOrderBodySchema = z.object({
  planId: z.string().uuid(),
});

export const verifyPaymentBodySchema = z.object({
  paymentUuid: z.string().uuid(),
  razorpayOrderId: z.string().min(1),
  razorpayPaymentId: z.string().min(1),
  razorpaySignature: z.string().min(1),
});
