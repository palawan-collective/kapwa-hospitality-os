import { describe, expect, it } from 'vitest';
import { isDemoEntryEnabled } from './demoEntry';

describe('isDemoEntryEnabled', () => {
  it('enables the demo entry on the dev server regardless of the flag', () => {
    expect(isDemoEntryEnabled(true, undefined)).toBe(true);
    expect(isDemoEntryEnabled(true, 'false')).toBe(true);
  });

  it('hides the demo entry in production builds without the explicit flag', () => {
    expect(isDemoEntryEnabled(false, undefined)).toBe(false);
    expect(isDemoEntryEnabled(false, 'false')).toBe(false);
    expect(isDemoEntryEnabled(false, '1')).toBe(false);
    expect(isDemoEntryEnabled(false, '')).toBe(false);
  });

  it('shows the demo entry outside the dev server only for an explicit true flag', () => {
    expect(isDemoEntryEnabled(false, 'true')).toBe(true);
    expect(isDemoEntryEnabled(false, true)).toBe(true);
  });
});