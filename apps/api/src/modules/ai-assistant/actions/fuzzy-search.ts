/**
 * The database search is a plain "contains" match, so "black sink" does not
 * find "Black Color Sink 25". This tries the whole phrase first, then each
 * word on its own, and ranks results by how many words they contain.
 * Nothing is invented: it only returns records the search already found.
 */
export async function multiWordSearch<T>(
  search: (q: string) => Promise<T[]>,
  query: string,
  textOf: (row: T) => string,
  limit = 8,
): Promise<T[]> {
  const phrase = query.trim();
  if (!phrase) return [];
  const direct = await search(phrase);
  if (direct.length > 0) return direct.slice(0, limit);

  const words = [
    ...new Set(
      phrase
        .toLowerCase()
        .split(/[^\p{L}\p{N}]+/u)
        .filter((w) => w.length >= 3),
    ),
  ];
  if (words.length < 2) return [];

  const found = new Map<string, { row: T; text: string }>();
  for (const word of words) {
    for (const row of await search(word)) {
      const text = textOf(row).toLowerCase();
      if (!found.has(text)) found.set(text, { row, text });
    }
  }
  return [...found.values()]
    .map((f) => ({
      ...f,
      score: words.filter((w) => f.text.includes(w)).length,
    }))
    .sort((a, b) => b.score - a.score)
    .slice(0, limit)
    .map((f) => f.row);
}
