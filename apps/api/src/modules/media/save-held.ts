import type { DriveService } from '../drive/drive.service';
import { DRIVE_MAX_FILE_BYTES, formatBytes } from '../drive/drive.types';
import type { HeldAttachment } from './attachment-hold';

export const driveFullMessage = (
  fileSize: number,
  usage: { freeBytes: number; quotaBytes: number },
) =>
  `Your Billing Baba Drive is full. This file is ${formatBytes(fileSize)} but only ${formatBytes(usage.freeBytes)} is free (limit ${formatBytes(usage.quotaBytes)}). It was not saved. Delete files you no longer need (ask me "show my Drive files") and send it again.`;

/** Saves held attachments to Drive and returns plain-text lines for the owner. Never throws. */
export async function saveHeldToDrive(
  drive: DriveService,
  scope: { accountId: string; businessId: string },
  held: HeldAttachment[],
): Promise<{ lines: string[]; saved: number }> {
  const lines: string[] = [];
  let saved = 0;
  let warning: string | null = null;
  let lastUsage: Awaited<ReturnType<DriveService['usage']>> | null = null;
  for (const item of held) {
    const a = item.analysis;
    try {
      const result = await drive.save(scope, {
        bytes: item.bytes,
        mimeType: item.mimeType,
        originalName: item.originalName,
        meta: a
          ? {
              title: a.title,
              category: a.category,
              summary: a.summary,
              keywords: a.keywords,
              extractedText: a.text,
              docDate: a.docDate,
            }
          : { title: item.fallbackTitle, category: 'other' },
      });
      if (result.ok) {
        saved += 1;
        warning = result.warning ?? warning;
        lastUsage = result.usage;
        lines.push(
          `✅ Saved to your Drive: "${result.file.title}" (${result.file.category}, ${formatBytes(result.file.fileSize)}).`,
        );
      } else if (result.reason === 'quota' && result.usage) {
        lines.push(driveFullMessage(item.bytes.byteLength, result.usage));
      } else if (result.reason === 'too_large') {
        lines.push(
          `That file is over ${formatBytes(DRIVE_MAX_FILE_BYTES)}, which is the most WhatsApp allows. It was not saved.`,
        );
      } else if (result.reason === 'blocked_type') {
        lines.push(
          'I cannot store that type of file (programs and installers are not allowed).',
        );
      } else {
        lines.push(
          'I could not store a file right now. Please send it again in a minute.',
        );
      }
    } catch {
      lines.push(
        'I could not store a file right now. Please send it again in a minute.',
      );
    }
  }
  if (lastUsage) {
    lines.push(
      `Drive: ${formatBytes(lastUsage.usedBytes)} of ${formatBytes(lastUsage.quotaBytes)} used (${lastUsage.percent}%).`,
    );
  }
  if (warning) lines.push(`⚠️ ${warning}`);
  return { lines, saved };
}
