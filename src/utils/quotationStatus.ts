import { QuotationStatus } from '../types/quotation';
import { UserRole } from '../types/database';

const ALL_STATUSES: QuotationStatus[] = [
  'draft',
  'generated',
  'sent',
  'accepted',
  'rejected',
];

const STAFF_NEXT_STATUSES: Record<QuotationStatus, QuotationStatus[]> = {
  draft: ['generated', 'sent'],
  generated: ['draft', 'sent'],
  sent: ['accepted', 'rejected'],
  accepted: [],
  rejected: [],
};

export const STATUS_LABELS: Record<QuotationStatus, string> = {
  draft: 'Draft',
  generated: 'Generated',
  sent: 'Sent',
  accepted: 'Accepted',
  rejected: 'Rejected',
};

/**
 * Returns the current status plus allowed next statuses for the given role.
 */
export function getAllowedStatusOptions(
  currentStatus: QuotationStatus,
  userRole: UserRole = 'admin'
): QuotationStatus[] {
  if (userRole === 'admin') {
    return ALL_STATUSES;
  }
  const allowed = new Set<QuotationStatus>([
    currentStatus,
    ...(STAFF_NEXT_STATUSES[currentStatus] || []),
  ]);
  return ALL_STATUSES.filter((status) => allowed.has(status));
}

export function isStatusFinalForRole(
  currentStatus: QuotationStatus,
  userRole: UserRole = 'admin'
): boolean {
  return userRole !== 'admin' && STAFF_NEXT_STATUSES[currentStatus].length === 0;
}
