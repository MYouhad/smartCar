import { useEffect, useMemo, useState } from 'react';
import { api } from '../../../services/api';
import '../../../styles/admin-pages.css';
import {
  formatDateTime,
  formatDisplayLabel,
  formatUniversityName,
} from '../../../utils/display';

type TargetUserInfo = {
  id: string;
  fullName: string;
  email: string;
  universityEmail: string | null;
  accountType: string;
  university: string;
  faculty: string | null;
  role: string;
  systemRole: string;
  status: string;
  verificationStatus: string;
};

type ActorUserInfo = {
  fullName: string;
  email: string;
  systemRole: string;
};

type LogRow = {
  id: string;
  firebaseUid: string;
  action: string;
  actorUid: string | null;
  reason: string | null;
  createdAt: string;
  targetUser: TargetUserInfo | null;
  actorUser: ActorUserInfo | null;
};

export default function ActivityLogsPage() {
  const [logs, setLogs] = useState<LogRow[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [actionFilter, setActionFilter] = useState('ALL');
  const [search, setSearch] = useState('');

  async function loadLogs() {
    setLoading(true);
    setError(null);
    try {
      const res = await api.get('/admin/activity-logs', { params: { limit: 150 } });
      setLogs((res.data.logs as LogRow[]) ?? []);
    } catch {
      setError('Unable to load activity logs.');
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    loadLogs();
  }, []);

  const filteredLogs = useMemo(() => {
    const q = search.trim().toLowerCase();
    return logs.filter((l) => {
      if (actionFilter !== 'ALL' && l.action !== actionFilter) return false;
      if (!q) return true;
      return [
        l.firebaseUid,
        l.actorUid,
        l.reason,
        l.action,
        l.targetUser?.fullName,
        l.targetUser?.email,
        l.targetUser?.universityEmail,
        l.targetUser?.university,
        l.targetUser?.accountType,
        l.actorUser?.fullName,
        l.actorUser?.email,
      ]
        .filter(Boolean)
        .some((v) => String(v).toLowerCase().includes(q));
    });
  }, [logs, actionFilter, search]);

  return (
    <div className="adm-page">
      <div className="adm-head">
        <div>
          <span className="adm-pill">Audit Trail</span>
          <h1>Activity Logs</h1>
          <p>Append-only administrative and verification audit history with full user context.</p>
        </div>
        <button type="button" className="adm-btn primary" onClick={loadLogs} disabled={loading}>
          ↻ Refresh
        </button>
      </div>

      {error && <div className="adm-toast err">{error}</div>}

      <div className="adm-toolbar">
        <input
          className="adm-input"
          type="search"
          placeholder="Search user name, email, university, UID, or reason..."
          value={search}
          onChange={(e) => setSearch(e.target.value)}
        />
        <select
          className="adm-select"
          value={actionFilter}
          onChange={(e) => setActionFilter(e.target.value)}
          aria-label="Filter by action"
        >
          <option value="ALL">All Actions</option>
          <option value="SUBMITTED">Submitted</option>
          <option value="APPROVED">Approved</option>
          <option value="REJECTED">Rejected</option>
          <option value="RESUBMISSION">Resubmission</option>
        </select>
      </div>

      <div className="adm-card">
        <div className="adm-table-wrap">
          <table className="adm-table">
            <thead>
              <tr>
                <th>Action</th>
                <th>Target User</th>
                <th>University &amp; Role</th>
                <th>Actor</th>
                <th>Details / Reason</th>
                <th>Timestamp</th>
              </tr>
            </thead>
            <tbody>
              {filteredLogs.map((l) => (
                <tr key={l.id}>
                  <td>
                    <span
                      className={`adm-badge ${
                        l.action === 'APPROVED'
                          ? 'ok'
                          : l.action === 'REJECTED'
                          ? 'err'
                          : l.action === 'RESUBMISSION'
                          ? 'warn'
                          : 'info'
                      }`}
                    >
                      {formatDisplayLabel(l.action)}
                    </span>
                  </td>
                  <td>
                    {l.targetUser ? (
                      <div>
                        <strong>{l.targetUser.fullName}</strong>
                        <div className="adm-sub">{l.targetUser.email}</div>
                        {l.targetUser.universityEmail && (
                          <div className="adm-sub">{l.targetUser.universityEmail}</div>
                        )}
                        <div className="adm-sub">
                          UID: <code>{l.firebaseUid}</code>
                        </div>
                      </div>
                    ) : (
                      <div>
                        <strong>Unknown user</strong>
                        <div className="adm-sub">
                          <code>{l.firebaseUid}</code>
                        </div>
                      </div>
                    )}
                  </td>
                  <td>
                    {l.targetUser ? (
                      <div>
                        <div>{formatUniversityName(l.targetUser.university)}</div>
                        <div className="adm-sub">
                          {formatDisplayLabel(l.targetUser.accountType)} ·{' '}
                          {formatDisplayLabel(l.targetUser.role)}
                          {l.targetUser.faculty ? ` · ${l.targetUser.faculty}` : ''}
                        </div>
                        <div style={{ marginTop: 4, display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                          <span
                            className={`adm-badge ${
                              l.targetUser.status === 'ACTIVE'
                                ? 'ok'
                                : l.targetUser.status === 'SUSPENDED'
                                ? 'err'
                                : 'warn'
                            }`}
                          >
                            {formatDisplayLabel(l.targetUser.status)}
                          </span>
                          <span className="adm-badge info">
                            {formatDisplayLabel(l.targetUser.verificationStatus)}
                          </span>
                        </div>
                      </div>
                    ) : (
                      '-'
                    )}
                  </td>
                  <td>
                    {l.actorUser ? (
                      <div>
                        <strong>{l.actorUser.fullName}</strong>
                        <div className="adm-sub">{l.actorUser.email}</div>
                        <div className="adm-sub">
                          Role: {formatDisplayLabel(l.actorUser.systemRole)}
                        </div>
                      </div>
                    ) : l.actorUid ? (
                      <code>{l.actorUid}</code>
                    ) : (
                      <span className="adm-sub">System</span>
                    )}
                  </td>
                  <td>{l.reason || '-'}</td>
                  <td>{formatDateTime(l.createdAt)}</td>
                </tr>
              ))}
            </tbody>
          </table>
          {!loading && filteredLogs.length === 0 && (
            <p className="adm-empty">No activity logs recorded.</p>
          )}
        </div>
      </div>
    </div>
  );
}
