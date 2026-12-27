import { describe, expect, it } from 'vitest';
import {
  allocateAmounts,
  formatMoney,
  fromMinorUnits,
  roundMoney,
  toMinorUnits,
} from './money';

describe('money foundation', () => {
  it('formats PHP, USD and EUR with the right symbol and locale', () => {
    expect(formatMoney(1234.5, 'PHP')).toBe('₱1,234.50');
    expect(formatMoney(1234.5, 'USD')).toBe('$1,234.50');
    expect(formatMoney(1234.5, 'EUR')).toBe('1.234,50\u00a0€');
  });

  it('rounds to two decimals', () => {
    expect(roundMoney(12.344, 'PHP')).toBe(12.34);
    expect(roundMoney(12.345, 'PHP')).toBe(12.35);
    expect(roundMoney(12.345, 'USD')).toBe(12.35);
  });

  it('converts between minor units and decimals', () => {
    expect(toMinorUnits(12.34, 'PHP')).toBe(1234);
    expect(fromMinorUnits(1234, 'PHP')).toBe(12.34);
    expect(toMinorUnits(12.34, 'EUR')).toBe(1234);
  });

  it('allocates the exact total with largest remainders', () => {
    const parts = allocateAmounts(100, [1, 1, 1]);
    expect(parts).toEqual([33.34, 33.33, 33.33]);
    expect(parts.reduce((a, b) => a + b, 0)).toBe(100);
    expect(allocateAmounts(1, [1, 1])).toEqual([0.5, 0.5]);
    expect(() => allocateAmounts(100, [0, 0])).toThrow();
  });
});
