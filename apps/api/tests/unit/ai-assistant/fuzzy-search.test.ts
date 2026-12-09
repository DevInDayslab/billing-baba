import { describe, expect, test } from 'bun:test';
import { multiWordSearch } from '../../../src/modules/ai-assistant/actions/fuzzy-search';

const CATALOGUE = [
  'Black Color Sink 25',
  'White Sink 20',
  'Black Pipe 10',
  'Basmati Rice',
];
const contains = (q: string) =>
  Promise.resolve(
    CATALOGUE.filter((n) => n.toLowerCase().includes(q.toLowerCase())),
  );
const run = (q: string) => multiWordSearch(contains, q, (n) => n);

describe('multiWordSearch', () => {
  test('one word that is part of the name finds it', async () => {
    expect(await run('sink')).toEqual(['Black Color Sink 25', 'White Sink 20']);
  });

  test('words in a different order or with gaps still find it, best match first', async () => {
    expect((await run('black sink'))[0]).toBe('Black Color Sink 25');
    expect(await run('black sink')).toContain('White Sink 20');
  });

  test('an exact phrase match is returned as is', async () => {
    expect(await run('Black Color Sink 25')).toEqual(['Black Color Sink 25']);
  });

  test('nothing found stays nothing found: no invented matches', async () => {
    expect(await run('badam')).toEqual([]);
    expect(await run('green tractor')).toEqual([]);
    expect(await run('  ')).toEqual([]);
  });

  test('very short words are ignored and results are capped', async () => {
    expect(await multiWordSearch(contains, 'zz qq', (n) => n)).toEqual([]);
    const many = Array.from({ length: 20 }, (_, i) => `Sink ${i}`);
    expect(
      await multiWordSearch(
        (q) => Promise.resolve(many.filter((n) => n.toLowerCase().includes(q))),
        'sink',
        (n) => n,
        5,
      ),
    ).toHaveLength(5);
  });
});
