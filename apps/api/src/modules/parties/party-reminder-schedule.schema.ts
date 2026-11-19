import { z } from 'zod';

export const partyReminderFrequencySchema = z.enum([
  'once',
  'daily',
  'weekly',
  'monthly',
  'custom',
]);

export const upsertPartyReminderScheduleBodySchema = z
  .object({
    frequency: partyReminderFrequencySchema,
    next_reminder_at: z.string().datetime(),
    custom_interval_days: z.coerce.number().int().min(1).max(365).optional(),
    send_copy_to_myself: z.boolean().optional(),
  })
  .superRefine((body, ctx) => {
    if (body.frequency === 'custom' && body.custom_interval_days == null) {
      ctx.addIssue({
        code: 'custom',
        message: 'custom_interval_days is required when frequency is custom',
        path: ['custom_interval_days'],
      });
    }
  });

export type UpsertPartyReminderScheduleBody = z.infer<
  typeof upsertPartyReminderScheduleBodySchema
>;

export type PartyReminderScheduleDto = {
  party_id: string;
  frequency: z.infer<typeof partyReminderFrequencySchema>;
  custom_interval_days: number | null;
  next_reminder_at: string;
  send_copy_to_myself: boolean;
};