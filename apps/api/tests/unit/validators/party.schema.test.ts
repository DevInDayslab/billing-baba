import { describe, expect, test } from 'bun:test';
import { createPartyBodySchema } from '../../../src/modules/parties/party.schema';

describe('party.schema', () => {
  test('accepts a valid party payload', () => {
    const result = createPartyBodySchema.safeParse({
      name: 'Acme Traders',
      party_type: 'customer',
      mobile: '9876543210',
      email: 'billing@acme.test',
      gstin: '27AABCU9603R1ZM',
      opening_balance: '100.50',
    });

    expect(result.success).toBe(true);
  });

  test('rejects invalid GSTIN and email', () => {
    const result = createPartyBodySchema.safeParse({
      name: 'Acme Traders',
      email: 'not-an-email',
      gstin: 'BAD-GSTIN',
    });

    expect(result.success).toBe(false);
  });

  test('requires a party name', () => {
    const result = createPartyBodySchema.safeParse({
      name: '   ',
    });

    expect(result.success).toBe(false);
  });
});

describe('party.schema mobile', () => {
  const parse = (mobile?: string) =>
    createPartyBodySchema.safeParse({ name: 'Walk-in Customer', mobile });

  test('mobile is optional', () => {
    const result = parse(undefined);
    expect(result.success).toBe(true);
    expect(result.success && result.data.mobile).toBeUndefined();
  });

  test('an empty mobile is treated as none', () => {
    const result = parse('   ');
    expect(result.success).toBe(true);
    expect(result.success && result.data.mobile).toBeUndefined();
  });

  test('a given mobile is normalized to 10 digits', () => {
    for (const input of ['+91 98765 43210', '09876543210', '9876543210']) {
      const result = parse(input);
      expect(result.success && result.data.mobile).toBe('9876543210');
    }
  });

  test('a given mobile must still have 10 digits', () => {
    expect(parse('12345').success).toBe(false);
    expect(parse('abc').success).toBe(false);
  });
});
