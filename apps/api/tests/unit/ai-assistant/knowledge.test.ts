import { describe, expect, test } from 'bun:test';
import {
  KNOWLEDGE,
  kbSearchTool,
  searchKnowledge,
} from '../../../src/modules/ai-assistant/knowledge';

describe('knowledge search', () => {
  test('finds the right article for English and Hinglish questions', () => {
    expect(searchKnowledge('what is a delivery challan')[0]?.title).toContain(
      'challan',
    );
    expect(searchKnowledge('challan kya hota hai')[0]?.title).toContain(
      'challan',
    );
    expect(searchKnowledge('how do I renew my licence')[0]?.title).toContain(
      'renew',
    );
    expect(
      searchKnowledge('quotation aur invoice mein farak')[0]?.title,
    ).toContain('Quotation');
    expect(searchKnowledge('how to add a new party')[0]?.title).toContain(
      'add a party',
    );
  });

  test('returns nothing for unrelated or empty queries', () => {
    expect(searchKnowledge('weather in mumbai')).toEqual([]);
    expect(searchKnowledge('  ')).toEqual([]);
  });

  test('never hard-codes prices', () => {
    for (const entry of KNOWLEDGE) {
      expect(entry.text).not.toMatch(/₹|\bRs\.?\s?\d|\d+\s?rupees/i);
    }
  });

  test('tool tells the model when nothing matches', async () => {
    const res = (await kbSearchTool.run(
      { accountId: 'a', businessId: 'b', role: 'owner' },
      { query: 'weather in mumbai' },
    )) as { articles: unknown[]; note?: string };
    expect(res.articles).toEqual([]);
    expect(res.note).toContain('do not know');
  });

  test('rejects extra arguments such as business_id', () => {
    expect(
      kbSearchTool.input.safeParse({ query: 'gst', business_id: 'x' }).success,
    ).toBe(false);
  });
});
