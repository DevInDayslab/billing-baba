import { describe, expect, test } from 'bun:test';
import {
  formatLineDetails,
  lineDetailsColumns,
  lineDetailsFromRow,
  lineDetailsToApi,
} from '../../../src/shared/documents/line-details';

describe('line details', () => {
  test('formats the set fields in a fixed order', () => {
    expect(
      formatLineDetails({
        expDate: '2027-03',
        batchNo: 'B7',
        serialNo: 'A1',
        size: 'XL',
        modelNo: 'M-2',
        mfgDate: '2026-01',
      }),
    ).toBe(
      'Serial: A1 · Batch: B7 · Model: M-2 · Mfg: 2026-01 · Exp: 2027-03 · Size: XL',
    );
  });

  test('empty or blank details give null', () => {
    expect(formatLineDetails({})).toBeNull();
    expect(formatLineDetails({ batchNo: '  ', serialNo: null })).toBeNull();
    expect(formatLineDetails(undefined)).toBeNull();
  });

  test('maps a stored line row and back to the add-line body', () => {
    const d = lineDetailsFromRow({
      serial_no: null,
      batch_no: 'B7',
      exp_date: '2027-03',
    });
    expect(d).toEqual({ batchNo: 'B7', expDate: '2027-03' });
    expect(lineDetailsToApi(d)).toEqual({ batch_no: 'B7', exp_date: '2027-03' });
    expect(lineDetailsToApi(undefined)).toEqual({});
  });

  test('copies a stored line record into line columns (quotation to invoice)', () => {
    expect(
      lineDetailsColumns({
        serial_no: 'SN-1',
        batch_no: null,
        model_no: 'M-2',
        exp_date: '2027-03',
        mfg_date: null,
        size: 'L',
      }),
    ).toEqual({
      serialNo: 'SN-1',
      batchNo: null,
      modelNo: 'M-2',
      mfgDate: null,
      expDate: '2027-03',
      size: 'L',
    });
  });
});
