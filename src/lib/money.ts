export type CurrencyCode = 'PHP' | 'USD' | 'EUR';

export interface CurrencyMeta {
  code: CurrencyCode;
  name: string;
  minorUnits: number;
  symbol: string;
  locale: string;
}

export const CURRENCIES: Record<CurrencyCode, CurrencyMeta> = {
  PHP: { code: 'PHP', name: 'Philippine Peso', minorUnits: 2, symbol: '₱', locale: 'en-PH' },
  USD: { code: 'USD', name: 'US Dollar', minorUnits: 2, symbol: '$', locale: 'en-US' },
  EUR: { code: 'EUR', name: 'Euro', minorUnits: 2, symbol: '€', locale: 'de-DE' },
};

const FACTOR = 100;

/**
 * Round a monetary amount to the currency's minor units.
 * Positive amounts use half-up; the implementation multiplies by 100 and applies
 * a tiny epsilon so binary floats like 1.005 do not round down.
 */
export function roundMoney(value: number, currency: CurrencyCode = 'PHP'): number {
  const factor = 10 ** CURRENCIES[currency].minorUnits;
  return Math.round((value + Number.EPSILON) * factor) / factor;
}

/** Convert a decimal amount to integer minor units (cents). */
export function toMinorUnits(value: number, currency: CurrencyCode = 'PHP'): number {
  return Math.round((value + Number.EPSILON) * FACTOR);
}

/** Convert integer minor units back to a decimal amount. */
export function fromMinorUnits(minorUnits: number, currency: CurrencyCode = 'PHP'): number {
  return minorUnits / FACTOR;
}

/** Format a monetary amount using the locale/symbol metadata for its currency. */
export function formatMoney(value: number, currency: CurrencyCode = 'PHP'): string {
  const meta = CURRENCIES[currency];
  return new Intl.NumberFormat(meta.locale, {
    style: 'currency',
    currency: meta.code,
    minimumFractionDigits: meta.minorUnits,
    maximumFractionDigits: meta.minorUnits,
  }).format(roundMoney(value, currency));
}

/**
 * Allocate an integer total across weights using the largest-remainder method.
 * The result sums exactly to `total` minor units and is deterministic.
 */
export function allocateMinorUnits(totalMinorUnits: number, weights: number[]): number[] {
  if (totalMinorUnits < 0) throw new Error('totalMinorUnits must be non-negative');
  if (weights.some((w) => !Number.isFinite(w) || w < 0)) throw new Error('weights must be non-negative finite numbers');
  const sum = weights.reduce((a, b) => a + b, 0);
  if (sum === 0) throw new Error('weights must not sum to zero');
  if (weights.length === 0) return [];

  const exact = weights.map((w) => (totalMinorUnits * w) / sum);
  const floors = exact.map(Math.floor);
  let remainder = totalMinorUnits - floors.reduce((a, b) => a + b, 0);
  const order = exact
    .map((value, index) => ({ index, fraction: value - Math.floor(value) }))
    .sort((a, b) => b.fraction - a.fraction || a.index - b.index);
  for (let i = 0; i < remainder; i += 1) floors[order[i % order.length].index] += 1;
  return floors;
}

/** Allocate a decimal total across weights, returning decimal amounts. */
export function allocateAmounts(total: number, weights: number[]): number[] {
  return allocateMinorUnits(toMinorUnits(total), weights).map((v) => fromMinorUnits(v));
}
