import { describe, expect, test } from 'bun:test';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

describe('drizzle migration journal', () => {
  test('includes item media migrations in contiguous order', () => {
    const journalPath = join(
      process.cwd(),
      'drizzle/migrations/meta/_journal.json',
    );
    const journal = JSON.parse(readFileSync(journalPath, 'utf8')) as {
      entries: Array<{ idx: number; tag: string }>;
    };

    const tags = journal.entries.map((entry) => entry.tag);
    expect(tags).toContain('0026_item_media');

    const idxs = journal.entries.map((entry) => entry.idx);
    for (let i = 0; i < idxs.length; i++) {
      expect(idxs[i]).toBe(i);
    }

    const itemMediaIndex = tags.indexOf('0026_item_media');
    expect(tags[itemMediaIndex - 1]).toBe('0025_business_branding_media');
    expect(tags[itemMediaIndex + 1]).toBe('0027_document_attachments');
    expect(tags).toContain('0030_media_processing_metadata');
  });

  test('journal lists every SQL migration file', () => {
    const migrationsDir = join(process.cwd(), 'drizzle/migrations');
    const journalPath = join(migrationsDir, 'meta/_journal.json');
    const journal = JSON.parse(readFileSync(journalPath, 'utf8')) as {
      entries: Array<{ tag: string }>;
    };
    const tags = new Set(journal.entries.map((entry) => entry.tag));

    const sqlFiles = readdirSync(migrationsDir).filter((name) =>
      name.endsWith('.sql'),
    );
    for (const file of sqlFiles) {
      const tag = file.replace(/\.sql$/, '');
      expect(tags.has(tag)).toBe(true);
    }
  });
});
