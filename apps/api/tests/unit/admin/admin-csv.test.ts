import { describe, expect, it } from 'bun:test';
import { csvCell, toCsv } from '../../../src/modules/admin/admin.csv';

describe('csv', () => {
  it('quotes commas, quotes and newlines', () => {
    expect(csvCell('a,b')).toBe('"a,b"');
    expect(csvCell('say "hi"')).toBe('"say ""hi"""');
    expect(csvCell('line1\nline2')).toBe('"line1\nline2"');
  });

  it('neutralises spreadsheet formulas', () => {
    expect(csvCell('=HYPERLINK("http://x")')).toStartWith('"\'=');
    expect(csvCell('+1+1')).toBe("'+1+1");
    expect(csvCell('+91 98765 43210')).toBe('+91 98765 43210');
    expect(csvCell('-5')).toBe('-5');
    expect(csvCell('@cmd')).toBe("'@cmd");
  });

  it('renders null as empty and adds a BOM and CRLF', () => {
    const out = toCsv(['A', 'B'], [[null, 1]]);
    expect(out.startsWith('﻿')).toBe(true);
    expect(out).toContain('A,B\r\n,1\r\n');
  });
});
