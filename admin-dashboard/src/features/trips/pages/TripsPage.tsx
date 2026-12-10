import { useEffect, useState } from 'react';
import { api } from '../../../services/api';
import PaginationControls, { type PaginationMetadata } from '../../../components/PaginationControls';
import '../../../styles/admin-pages.css';
import { formatDateTime, formatDisplayLabel } from '../../../utils/display';

type TripRow = {
  id: string;
  origin: string;
  destination: string;
  departureAt: string;
  seats: number;
  contributionDh: number | null;
  status: 'published' | 'in_progress' | 'completed' | 'cancelled';
  driver: { fullName: string; email: string } | null;
  vehicle: { make: string; model: string; registrationNumber: string } | null;
};

export default function TripsPage() {
  const [trips, setTrips] = useState<TripRow[]>([]);
  const [statusFilter, setStatusFilter] = useState('ALL');
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [pagination, setPagination] = useState<PaginationMetadata | null>(null);
  const [loading, setLoading] = useState(false);
  const [toast, setToast] = useState<{ type: 'ok' | 'err'; text: string } | null>(null);

  async function loadTrips(pageToLoad = page) {
    setLoading(true);
    try {
      const res = await api.get('/admin/trips', {
        params: { status: statusFilter, search: search.trim() || undefined, page: pageToLoad },
      });
      const nextPagination = res.data.pagination as PaginationMetadata;
      if (pageToLoad > Math.max(1, nextPagination.totalPages)) {
        setPage(Math.max(1, nextPagination.totalPages));
        return;
      }
      setTrips((res.data.trips as TripRow[]) ?? []);
      setPagination(nextPagination);
    } catch {
      setToast({ type: 'err', text: 'Unable to load trips.' });
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    void loadTrips(page);
  }, [statusFilter, page]);

  function searchTrips() {
    if (page !== 1) {
      setPage(1);
      return;
    }
    void loadTrips(1);
  }

  async function cancelTrip(trip: TripRow) {
    const reason = window.prompt(`Cancellation reason for ${trip.origin} -> ${trip.destination}:`) || '';
    if (!reason.trim()) return;
    setLoading(true);
    setToast(null);
    try {
      await api.post(`/admin/trips/${trip.id}/cancel`, { reason });
      setToast({ type: 'ok', text: 'Trip cancelled and logged.' });
      await loadTrips();
    } catch {
      setToast({ type: 'err', text: 'Unable to cancel trip.' });
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="adm-page">
      <div className="adm-head">
        <div>
          <span className="adm-pill">Operations</span>
          <h1>Trip Management</h1>
          <p>Monitor published, active, and completed campus carpool trips.</p>
        </div>
        <button type="button" className="adm-btn primary" onClick={() => void loadTrips()} disabled={loading}>
          ↻ Refresh
        </button>
      </div>

      <div className="adm-toolbar">
        <div className="adm-filters">
          {['ALL', 'published', 'in_progress', 'completed', 'cancelled'].map((st) => (
            <button
              key={st}
              type="button"
              className={`adm-tab ${statusFilter === st ? 'active' : ''}`}
              onClick={() => {
                setPage(1);
                setStatusFilter(st);
              }}
            >
              {formatDisplayLabel(st)}
            </button>
          ))}
        </div>
        <div className="adm-form-row">
          <input
            className="adm-input"
            placeholder="Search origin, destination, driver..."
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && searchTrips()}
          />
          <button type="button" className="adm-btn neutral" onClick={searchTrips}>
            Search
          </button>
        </div>
      </div>

      {toast && <div className={`adm-toast ${toast.type}`}>{toast.text}</div>}

      <div className="adm-card">
        <div className="adm-table-wrap">
          <table className="adm-table">
            <thead>
              <tr>
                <th>Route</th>
                <th>Driver &amp; Vehicle</th>
                <th>Departure</th>
                <th>Seats / Price</th>
                <th>Status</th>
                <th>Actions</th>
              </tr>
            </thead>
            <tbody>
              {trips.map((t) => (
                <tr key={t.id}>
                  <td>
                    <strong>{t.origin} → {t.destination}</strong>
                  </td>
                  <td>
                    <div>{t.driver?.fullName || '-'}</div>
                    <div className="adm-sub">
                      {t.vehicle ? `${t.vehicle.make} ${t.vehicle.model} (${t.vehicle.registrationNumber})` : '-'}
                    </div>
                  </td>
                  <td>{formatDateTime(t.departureAt)}</td>
                  <td>
                    {t.seats} seats • {t.contributionDh ?? 0} MAD
                  </td>
                  <td>
                    <span
                      className={`adm-badge ${
                        t.status === 'completed'
                          ? 'ok'
                          : t.status === 'cancelled'
                          ? 'err'
                          : 'info'
                      }`}
                    >
                      {formatDisplayLabel(t.status)}
                    </span>
                  </td>
                  <td>
                    {t.status !== 'cancelled' && t.status !== 'completed' && (
                      <button
                        type="button"
                        className="adm-btn danger"
                        disabled={loading}
                        onClick={() => cancelTrip(t)}
                      >
                        Cancel Trip
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          {!loading && trips.length === 0 && <p className="adm-empty">No trips found.</p>}
        </div>
        <PaginationControls
          pagination={pagination}
          loading={loading}
          onPageChange={setPage}
        />
      </div>
    </div>
  );
}
