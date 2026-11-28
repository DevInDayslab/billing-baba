import { describe, expect, test } from 'bun:test';
import { decodeCursor, nextPullCursor } from '../../../src/modules/sync/cursor';
import { ZERO_UUID } from '../../../src/modules/sync/sync.constants';

const now = new Date('2026-06-01T10:00:00.000Z');
const id = '11111111-1111-4111-8111-111111111111';
const at = (time: string) => ({ t: `2026-06-01T${time}.000Z`, i: id });

function next(input: {
  previous: { t: string; i: string };
  last: { t: string; i: string } | null;
  hasMore?: boolean;
}) {
  return decodeCursor(
    nextPullCursor({ hasMore: false, now, safetyLagMs: 15_000, ...input }),
  );
}

describe('nextPullCursor', () => {
  test('stays put when nothing changed', () => {
    expect(next({ previous: at('09:00:00'), last: null })).toEqual(
      at('09:00:00'),
    );
  });

  test('continues after the last row while more pages remain', () => {
    expect(
      next({ previous: at('09:00:00'), last: at('09:59:59'), hasMore: true }),
    ).toEqual(at('09:59:59'));
  });

  test('moves past rows older than the safety window', () => {
    expect(next({ previous: at('09:00:00'), last: at('09:30:00') })).toEqual(
      at('09:30:00'),
    );
  });

  test('holds back to the safety window for very recent rows', () => {
    expect(next({ previous: at('09:00:00'), last: at('09:59:59') })).toEqual({
      t: '2026-06-01T09:59:45.000Z',
      i: ZERO_UUID,
    });
  });

  test('never moves backwards', () => {
    expect(next({ previous: at('09:59:50'), last: at('09:59:59') })).toEqual(
      at('09:59:50'),
    );
  });
});
