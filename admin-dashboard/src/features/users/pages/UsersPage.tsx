import { useEffect, useState } from 'react';
import { api } from '../../../services/api';
import PaginationControls, { type PaginationMetadata } from '../../../components/PaginationControls';
import '../../../styles/admin-pages.css';
import { formatDisplayLabel, formatUniversityName } from '../../../utils/display';

type UserRow = {
  id: string;
  firebaseUid: string;
  fullName: string;
  email: string;
  universityEmail: string | null;
  accountType: string;
  university: string;
  role: string;
  verificationStatus: string;
  status: 'PENDING' | 'ACTIVE' | 'SUSPENDED';
  createdAt: string;
};

export default function UsersPage() {
  const [users, setUsers] = useState<UserRow[]>([]);
  const [statusFilter, setStatusFilter] = useState('ALL');
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [pagination, setPagination] = useState<PaginationMetadata | null>(null);
  const [loading, setLoading] = useState(false);
  const [toast, setToast] = useState<{ type: 'ok' | 'err'; text: string } | null>(null);

  async function loadUsers(pageToLoad = page) {
    setLoading(true);
    try {
      const res = await api.get('/admin/users', {
        params: { status: statusFilter, search: search.trim() || undefined, page: pageToLoad },
      });
      const nextPagination = res.data.pagination as PaginationMetadata;
      if (pageToLoad > Math.max(1, nextPagination.totalPages)) {
        setPage(Math.max(1, nextPagination.totalPages));
        return;
      }
      setUsers((res.data.users as UserRow[]) ?? []);
      setPagination(nextPagination);
    } catch {
      setToast({ type: 'err', text: 'Unable to load users.' });
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    void loadUsers(page);
  }, [statusFilter, page]);

  function searchUsers() {
    if (page !== 1) {
      setPage(1);
      return;
    }
    void loadUsers(1);
  }

  async function toggleStatus(user: UserRow) {
    const nextStatus = user.status === 'SUSPENDED' ? 'ACTIVE' : 'SUSPENDED';
    let reason = '';
    if (nextStatus === 'SUSPENDED') {
      reason = window.prompt(`Enter suspension reason for ${user.fullName}:`) || '';
      if (!reason.trim()) return;
    } else if (!window.confirm(`Reactivate account for ${user.fullName}?`)) {
      return;
    }

    setLoading(true);
    setToast(null);
    try {
      await api.patch(`/admin/users/${user.firebaseUid}/status`, {
        status: nextStatus,
        reason,
      });
      setToast({
        type: 'ok',
        text: `${user.fullName}'s account is now ${formatDisplayLabel(nextStatus).toLowerCase()}.`,
      });
      await loadUsers();
    } catch {
      setToast({ type: 'err', text: 'Unable to update user status.' });
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="adm-page">
      <div className="adm-head">
        <div>
          <span className="adm-pill">Directory &amp; Access</span>
          <h1>User Management</h1>
          <p>Inspect accounts, verification statuses, and suspend or reactivate users.</p>
        </div>
        <button type="button" className="adm-btn primary" onClick={() => void loadUsers()} disabled={loading}>
          ↻ Refresh
        </button>
      </div>

      <div className="adm-toolbar">
        <div className="adm-filters">
          {['ALL', 'ACTIVE', 'PENDING', 'SUSPENDED'].map((st) => (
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
            placeholder="Search name, email, university..."
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && searchUsers()}
          />
          <button type="button" className="adm-btn neutral" onClick={searchUsers}>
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
                <th>User</th>
                <th>University</th>
                <th>Type / Role</th>
                <th>Verification</th>
                <th>Account Status</th>
                <th>Actions</th>
              </tr>
            </thead>
            <tbody>
              {users.map((u) => (
                <tr key={u.id}>
                  <td>
                    <strong>{u.fullName}</strong>
                    <div className="adm-sub">{u.email}</div>
                    {u.universityEmail && <div className="adm-sub">EDU: {u.universityEmail}</div>}
                  </td>
                  <td>{u.university ? formatUniversityName(u.university) : '-'}</td>
                  <td>
                    {formatDisplayLabel(u.accountType)} • {formatDisplayLabel(u.role)}
                  </td>
                  <td>
                    <span
                      className={`adm-badge ${
                        u.verificationStatus === 'APPROVED'
                          ? 'ok'
                          : u.verificationStatus === 'REJECTED'
                          ? 'err'
                          : 'warn'
                      }`}
                    >
                      {formatDisplayLabel(u.verificationStatus)}
                    </span>
                  </td>
                  <td>
                    <span
                      className={`adm-badge ${
                        u.status === 'ACTIVE' ? 'ok' : u.status === 'SUSPENDED' ? 'err' : 'warn'
                      }`}
                    >
                      {formatDisplayLabel(u.status)}
                    </span>
                  </td>
                  <td>
                    <div className="adm-actions">
                      <button
                        type="button"
                        className={`adm-btn ${u.status === 'SUSPENDED' ? 'primary' : 'danger'}`}
                        disabled={loading}
                        onClick={() => toggleStatus(u)}
                      >
                        {u.status === 'SUSPENDED' ? 'Reactivate' : 'Suspend'}
                      </button>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          {!loading && users.length === 0 && <p className="adm-empty">No users found.</p>}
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
