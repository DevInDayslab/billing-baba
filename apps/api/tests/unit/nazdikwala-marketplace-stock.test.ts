import { describe, expect, test } from 'bun:test';
import {
  NAZDIKWALA_MARKETPLACE_DOCUMENT_SERIES,
  shouldSkipStockForNazdikwalaMarketplaceSeries,
} from '../../src/modules/sales/sales-finalize.service';

describe('Nazdikwala marketplace stock on finalize', () => {
  test('NW-MKT series skips ledger stock (movement intent owns deduction)', () => {
    expect(NAZDIKWALA_MARKETPLACE_DOCUMENT_SERIES).toBe('NW-MKT');
    expect(shouldSkipStockForNazdikwalaMarketplaceSeries('NW-MKT')).toBe(true);
    expect(shouldSkipStockForNazdikwalaMarketplaceSeries('INV')).toBe(false);
  });
});
