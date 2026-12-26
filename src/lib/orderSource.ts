/**
 * Where an order came from.
 *
 * KAPWA orders enter the same `orders` table through several doors:
 *
 *   online  — guest self-service: Guest Portal, TALA chat (guest-tools), or
 *             the menu page in `guest-order` mode.
 *   pos     — staff-entered at the counter/table (CartDrawer staff mode,
 *             StaffOrdersView, TabInvoice, admin "add items").
 *   import  — historical rows loaded from a CSV import.
 *
 * The kitchen/bar boards use this to badge each ticket and to offer
 * All / Online / POS filter chips, so online and POS orders are never
 * confused — and never missed — on the same rail.
 *
 * Orders created before the `source` column existed have no stamp; those are
 * derived from the fields the old inserts did write (`staff_name` is forced
 * to 'Guest Self-Service' on both guest paths, and holds the employee name
 * on staff paths), so legacy tickets still badge correctly.
 */

export type OrderSource = 'online' | 'pos' | 'import';

export const ORDER_SOURCE_LABELS: Record<OrderSource, string> = {
  online: 'Online',
  pos: 'POS',
  import: 'Import',
};

const KNOWN_SOURCES = new Set<string>(['online', 'pos', 'import']);

interface SourceLikeOrder {
  source?: string | null;
  staff_name?: string | null;
}

export function deriveOrderSource(order: SourceLikeOrder): OrderSource {
  const stamped = typeof order.source === 'string' ? order.source.trim().toLowerCase() : '';
  if (KNOWN_SOURCES.has(stamped)) return stamped as OrderSource;

  const staffName = (order.staff_name || '').trim();
  if (staffName === 'Guest Self-Service') return 'online';
  return 'pos';
}
