import type { DocumentAnalysis } from './analyzer';

export type HeldAttachment = {
  bytes: Uint8Array;
  mimeType: string;
  /** Present when the file is a photo or PDF that was read. */
  analysis: DocumentAnalysis | null;
  /** Title hint when nothing could be read (file name, caption). */
  fallbackTitle: string;
  originalName: string | null;
  /** A photo or PDF the model could not read (temporary problem). */
  readFailed?: boolean;
};

type Entry = { items: HeldAttachment[]; expiresAt: number };

/**
 * The files from the owner's latest message, kept in memory for a short time so
 * a follow-up ("save it to Drive", "party is Sharma") can use them. Keyed by the
 * phone number; nothing is written anywhere until the owner asks.
 */
export class AttachmentHold {
  private readonly map = new Map<string, Entry>();

  constructor(
    private readonly ttlMs = 20 * 60_000,
    private readonly now: () => number = Date.now,
    private readonly maxPhones = 50,
  ) {}

  set(phone: string, items: HeldAttachment[]): void {
    this.sweep();
    if (!items.length) {
      this.map.delete(phone);
      return;
    }
    this.map.set(phone, { items, expiresAt: this.now() + this.ttlMs });
    while (this.map.size > this.maxPhones) {
      const oldest = this.map.keys().next().value;
      if (oldest === undefined) break;
      this.map.delete(oldest);
    }
  }

  get(phone: string): HeldAttachment[] {
    const entry = this.map.get(phone);
    if (!entry || entry.expiresAt <= this.now()) {
      this.map.delete(phone);
      return [];
    }
    return entry.items;
  }

  clear(phone: string): void {
    this.map.delete(phone);
  }

  private sweep(): void {
    const t = this.now();
    for (const [k, v] of this.map) if (v.expiresAt <= t) this.map.delete(k);
  }
}
