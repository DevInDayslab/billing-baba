import { describe, expect, test } from 'bun:test';
import { parseEnrichmentResponse } from '../../../src/modules/inventory/library-enrichment.gemini';
import {
  alignCategory,
  buildDraft,
  missingDetails,
  type TaxonomyPair,
  type VendorProduct,
} from '../../../src/modules/inventory/library-sync.merge';

const taxonomy: TaxonomyPair[] = [
  { industry: 'Grocery', category: 'Dairy' },
  { industry: 'Grocery', category: 'Household Items' },
  { industry: 'Personal Care and Home', category: 'Household Items' },
  {
    industry: 'Personal Care and Home',
    category: 'Detergents and Washing Soaps',
  },
];

const vendor = (overrides: Partial<VendorProduct> = {}): VendorProduct => ({
  name: 'FINA DETERGENT 1KG',
  category: null,
  brand: null,
  hsnCode: null,
  mrp: null,
  taxRate: null,
  baseUnit: 'PCS',
  barcode: null,
  businessCategory: null,
  ...overrides,
});

describe('alignCategory', () => {
  test('a vendor category the library has wins over Gemini', () => {
    expect(
      alignCategory(
        'detergents & washing soaps',
        { industry: 'Grocery', category: 'Dairy' },
        taxonomy,
      ),
    ).toEqual({
      industry: 'Personal Care and Home',
      category: 'Detergents and Washing Soaps',
    });
  });

  test("Gemini's industry breaks a tie between same-named categories", () => {
    expect(
      alignCategory(
        'Household Items',
        { industry: 'personal care and home' },
        taxonomy,
      ).industry,
    ).toBe('Personal Care and Home');
  });

  test('an unknown vendor category falls back to the Gemini choice', () => {
    expect(
      alignCategory(
        'My shelf 2',
        { industry: 'grocery', category: 'DAIRY' },
        taxonomy,
      ),
    ).toEqual({ industry: 'Grocery', category: 'Dairy' });
  });

  test('a new category is added under an existing industry', () => {
    expect(
      alignCategory(
        null,
        { industry: 'grocery', category: 'pet food' },
        taxonomy,
      ),
    ).toEqual({ industry: 'Grocery', category: 'Pet Food' });
  });

  test('no category at all goes to Others', () => {
    expect(alignCategory(null, {}, taxonomy)).toEqual({
      industry: 'Others',
      category: 'Others',
    });
  });
});

describe('buildDraft', () => {
  test('Gemini fills everything the vendor left empty', () => {
    const draft = buildDraft(
      vendor(),
      {
        canonicalName: 'Fena Detergent 1kg',
        brand: 'Fena',
        industry: 'Personal Care and Home',
        category: 'Detergents and Washing Soaps',
        mrp: 95,
        hsnCode: '3402',
        taxRate: 18,
        baseUnit: 'pkt',
      },
      taxonomy,
    );

    expect(draft).toEqual({
      industry: 'Personal Care and Home',
      category: 'Detergents and Washing Soaps',
      brand: 'Fena',
      name: 'Fena Detergent 1kg',
      mrp: '95',
      salePrice: '95',
      hsnCode: '3402',
      taxRate: '18',
      baseUnit: 'pkt',
      barcode: null,
    });
    expect(missingDetails(draft)).toEqual([]);
  });

  test('vendor values win when valid', () => {
    const draft = buildDraft(
      vendor({
        brand: 'FINA',
        hsnCode: '34022010',
        mrp: '99.0000',
        taxRate: '5.0000',
        baseUnit: 'Box',
        barcode: '8901030865275',
      }),
      { brand: 'Other', mrp: 50, hsnCode: '1111', taxRate: 18, baseUnit: 'kg' },
      taxonomy,
    );

    expect(draft).toMatchObject({
      brand: 'Fina',
      hsnCode: '34022010',
      mrp: '99',
      salePrice: '99',
      taxRate: '5',
      baseUnit: 'box',
      barcode: '8901030865275',
    });
  });

  test('a 0% GST rate set by the vendor is kept', () => {
    expect(
      buildDraft(vendor({ taxRate: '0.0000' }), { taxRate: 18 }, taxonomy)
        .taxRate,
    ).toBe('0');
  });

  test('a suggested name that changes the pack size is ignored', () => {
    expect(
      buildDraft(vendor(), { canonicalName: 'Fena Detergent 500g' }, taxonomy)
        .name,
    ).toBe('Fina Detergent 1kg');
  });

  test('invalid values are dropped and reported as missing', () => {
    const draft = buildDraft(
      vendor({ mrp: '0.0000' }),
      { mrp: -4, hsnCode: 'soap', taxRate: 17, brand: '  ' },
      taxonomy,
    );

    expect(draft).toMatchObject({
      mrp: null,
      salePrice: '0',
      hsnCode: null,
      taxRate: null,
      brand: null,
      baseUnit: 'pcs',
    });
    expect(missingDetails(draft)).toEqual([
      'brand',
      'mrp',
      'hsnCode',
      'taxRate',
    ]);
  });

  test('in-store and malformed barcodes are not published', () => {
    for (const barcode of ['2000000000015', 'ABC8901030865275', '12345']) {
      expect(buildDraft(vendor({ barcode }), {}, taxonomy).barcode).toBeNull();
    }
  });
});

describe('parseEnrichmentResponse', () => {
  test('keys answers by ref', () => {
    const results = parseEnrichmentResponse(
      '```json\n{"items":[{"ref":"1","isProduct":true},{"ref":2},null]}\n```',
    );
    expect([...results.keys()]).toEqual(['1', '2']);
    expect(results.get('1')).toEqual({ isProduct: true });
  });

  test('rejects a reply without an item list', () => {
    expect(() => parseEnrichmentResponse('{"found":false}')).toThrow();
  });
});
