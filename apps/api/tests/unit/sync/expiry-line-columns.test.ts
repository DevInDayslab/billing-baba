import { describe, expect, test } from 'bun:test';
import { ROW_ENTITIES } from '../../../src/modules/sync/apply/row-entities';
import {
  purchaseDocumentLines,
} from '../../../src/db/schema/purchases/tables';
import { salesDocumentLines } from '../../../src/db/schema/sales/tables';

describe('expiry tracking line columns', () => {
  test('purchase lines accept batch, expiry and mfg dates', () => {
    const entity = ROW_ENTITIES.purchase_document_lines;
    const values = entity.fromPayload({
      batch_no: 'B-1',
      exp_date: '2027-03-31',
      mfg_date: '2026-03-01',
      bogus_column: 'x',
    });
    expect(values).toEqual({
      batchNo: 'B-1',
      expDate: '2027-03-31',
      mfgDate: '2026-03-01',
    });
  });

  test('sales lines accept batch allocations json', () => {
    const entity = ROW_ENTITIES.sales_document_lines;
    const json = '[{"batch_no":"A","qty":2}]';
    const values = entity.fromPayload({ batch_allocations: json });
    expect(values).toEqual({ batchAllocations: json });
  });

  test('wire payload exposes the new columns in snake_case', () => {
    const wire = ROW_ENTITIES.purchase_document_lines.toPayload({
      batchNo: 'B-1',
      expDate: '2027-03-31',
      mfgDate: null,
    });
    expect(wire).toEqual({
      batch_no: 'B-1',
      exp_date: '2027-03-31',
      mfg_date: null,
    });
    expect(
      ROW_ENTITIES.sales_document_lines.toPayload({ batchAllocations: '[]' }),
    ).toEqual({ batch_allocations: '[]' });
  });

  test('tables define the columns', () => {
    expect(purchaseDocumentLines.batchNo).toBeDefined();
    expect(purchaseDocumentLines.expDate).toBeDefined();
    expect(purchaseDocumentLines.mfgDate).toBeDefined();
    expect(salesDocumentLines.batchAllocations).toBeDefined();
  });
});
