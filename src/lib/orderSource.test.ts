import { describe, expect, it } from 'vitest';
import { deriveOrderSource } from './orderSource';

describe('deriveOrderSource', () => {
  it('trusts an explicit source stamp', () => {
    expect(deriveOrderSource({ source: 'online', staff_name: 'Maria' })).toBe('online');
    expect(deriveOrderSource({ source: 'pos', staff_name: 'Guest Self-Service' })).toBe('pos');
    expect(deriveOrderSource({ source: 'import' })).toBe('import');
  });

  it('reads legacy guest orders stamped via staff_name', () => {
    expect(deriveOrderSource({ source: null, staff_name: 'Guest Self-Service' })).toBe('online');
    expect(deriveOrderSource({ staff_name: 'Guest Self-Service' })).toBe('online');
  });

  it('reads legacy staff-entered orders by employee name', () => {
    expect(deriveOrderSource({ source: null, staff_name: 'Juan Dela Cruz' })).toBe('pos');
  });

  it('falls back to POS when nothing is recorded', () => {
    expect(deriveOrderSource({})).toBe('pos');
    expect(deriveOrderSource({ source: 'carrier-pigeon', staff_name: '' })).toBe('pos');
    expect(deriveOrderSource({ source: '  ONLINE ' })).toBe('online');
  });
});
