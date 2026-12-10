import { formatNumber } from '../utils/display';

export type PaginationMetadata = {
  page: number;
  pageSize: number;
  total: number;
  totalPages: number;
};

type PaginationControlsProps = {
  pagination: PaginationMetadata | null;
  loading: boolean;
  onPageChange: (page: number) => void;
};

export default function PaginationControls({
  pagination,
  loading,
  onPageChange,
}: PaginationControlsProps) {
  if (!pagination) return null;

  const firstItem = pagination.total === 0 ? 0 : (pagination.page - 1) * pagination.pageSize + 1;
  const lastItem = Math.min(pagination.page * pagination.pageSize, pagination.total);
  const totalPages = Math.max(1, pagination.totalPages);

  return (
    <nav className="adm-pagination" aria-label="Pagination">
      <span className="adm-pagination-summary">
        Showing {formatNumber(firstItem)}–{formatNumber(lastItem)} of {formatNumber(pagination.total)}
      </span>
      <div className="adm-pagination-controls">
        <button
          type="button"
          className="adm-btn neutral"
          disabled={loading || pagination.page <= 1}
          onClick={() => onPageChange(pagination.page - 1)}
        >
          Previous
        </button>
        <span aria-live="polite">
          Page {pagination.page} of {totalPages}
        </span>
        <button
          type="button"
          className="adm-btn neutral"
          disabled={loading || pagination.page >= totalPages}
          onClick={() => onPageChange(pagination.page + 1)}
        >
          Next
        </button>
      </div>
    </nav>
  );
}
