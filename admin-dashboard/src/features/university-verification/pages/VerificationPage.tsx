import { useEffect, useMemo, useState } from 'react';
import { api } from '../../../services/api';
import {
  formatDateTime,
  formatDisplayLabel,
  formatNumber,
  formatUniversityName,
} from '../../../utils/display';
import './verification.css';

type VerificationStatus = 'not_submitted' | 'pending' | 'approved' | 'declined';

type RequestItem = {
  id: string | null;
  firebaseUid: string;
  fullName: string;
  email: string;
  accountType: string;
  universityId: string | null;
  university: string;
  universityEmail: string | null;
  studentId: string | null;
  faculty: string | null;
  department: string | null;
  status: VerificationStatus;
  submittedAt: string | null;
  rejectionReason: string | null;
};

type AuditItem = {
  id: string;
  action: string;
  actorUid: string | null;
  reason: string | null;
  createdAt: string;
};

const QUICK_REASONS = [
  'Blurry / Illegible photo',
  'Expired Student ID',
  'Name mismatch with .edu',
  'Invalid academic year',
];

function getInitials(name?: string | null) {
  const parts = String(name || 'U').trim().split(/\s+/);
  return parts.slice(0, 2).map((p) => p[0]?.toUpperCase() || '').join('') || 'U';
}

export default function VerificationPage() {
  const [status, setStatus] = useState<'pending' | 'approved' | 'declined' | 'all'>('pending');
  const [searchQuery, setSearchQuery] = useState('');
  const [allRequests, setAllRequests] = useState<RequestItem[]>([]);
  const [selected, setSelected] = useState<RequestItem | null>(null);
  const [audits, setAudits] = useState<AuditItem[]>([]);
  const [cardUrl, setCardUrl] = useState('');
  const [profilePhotoUrl, setProfilePhotoUrl] = useState('');
  const [reason, setReason] = useState('');
  const [zoom, setZoom] = useState(100);
  const [rotation, setRotation] = useState(0);
  const [loading, setLoading] = useState(false);
  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null);

  async function loadRequests(nextStatus = status) {
    setLoading(true);
    try {
      const response = await api.get('/verification/admin/requests', {
        params: { status: 'ALL' },
      });
      const all = (response.data.requests as RequestItem[]) ?? [];
      setAllRequests(all);
      const visible = nextStatus === 'all' ? all : all.filter((r) => r.status === nextStatus);
      setSelected((curr) => visible.find((r) => r.firebaseUid === curr?.firebaseUid) ?? visible[0] ?? null);
    } catch {
      setToast({ type: 'error', text: 'Unable to load verification requests.' });
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    loadRequests(status);
  }, [status]);

  async function openRequest(request: RequestItem) {
    setSelected(request);
    setReason('');
    setZoom(100);
    setRotation(0);
    setCardUrl('');
    setProfilePhotoUrl('');
    setAudits([]);

    try {
      const detailRes = await api.get(`/verification/admin/requests/${request.firebaseUid}`);
      setAudits((detailRes.data.auditHistory as AuditItem[]) ?? []);
    } catch {
      // ignore audit load error
    }

    try {
      const cardRes = await api.get(`/verification/admin/requests/${request.firebaseUid}/card`, {
        responseType: 'blob',
      });
      setCardUrl(URL.createObjectURL(cardRes.data));
    } catch {
      setToast({ type: 'error', text: 'The student card could not be loaded.' });
    }

    try {
      const photoRes = await api.get(
        `/verification/admin/requests/${request.firebaseUid}/profile-photo`,
        { responseType: 'blob' },
      );
      setProfilePhotoUrl(URL.createObjectURL(photoRes.data));
    } catch {
      // profile photo optional for older records
    }
  }

  useEffect(() => {
    if (selected) {
      openRequest(selected);
    }
  }, [selected?.firebaseUid]);

  useEffect(() => () => {
    if (cardUrl) URL.revokeObjectURL(cardUrl);
    if (profilePhotoUrl) URL.revokeObjectURL(profilePhotoUrl);
  }, [cardUrl, profilePhotoUrl]);

  async function decide(decision: 'APPROVED' | 'DECLINED') {
    if (!selected) return;
    if (decision === 'DECLINED' && !reason.trim()) {
      setToast({ type: 'error', text: 'A rejection reason is required.' });
      return;
    }
    setLoading(true);
    setToast(null);
    try {
      await api.post(`/verification/admin/requests/${selected.firebaseUid}/decision`, {
        decision,
        reason,
      });
      setToast({
        type: 'success',
        text:
          decision === 'APPROVED'
            ? `Access approved! ${selected.fullName} is now verified for campus carpooling.`
            : `Verification declined for ${selected.fullName}.`,
      });
      await loadRequests(status);
    } catch (error: unknown) {
      setToast({
        type: 'error',
        text:
          (error as { response?: { data?: { error?: string } } }).response?.data?.error ||
          'The decision could not be saved.',
      });
    } finally {
      setLoading(false);
    }
  }

  const counts = useMemo(() => {
    const pending = allRequests.filter((r) => r.status === 'pending').length;
    const approved = allRequests.filter((r) => r.status === 'approved').length;
    const declined = allRequests.filter((r) => r.status === 'declined').length;
    const total = allRequests.length;
    const passRate = approved + declined > 0 ? Math.round((approved / (approved + declined)) * 100) : 100;
    return { pending, approved, declined, total, passRate };
  }, [allRequests]);

  const filteredRequests = useMemo(() => {
    const byStatus = status === 'all' ? allRequests : allRequests.filter((r) => r.status === status);
    const q = searchQuery.trim().toLowerCase();
    if (!q) return byStatus;
    return byStatus.filter((r) =>
      [r.fullName, r.email, r.universityEmail, r.university, r.faculty]
        .filter(Boolean)
        .some((v) => String(v).toLowerCase().includes(q)),
    );
  }, [allRequests, status, searchQuery]);

  return (
    <section className="kc-page">
      <div className="kc-header-row">
        <div>
          <div className="kc-eyebrow-row">
            <span className="kc-tier-pill">Campus Safety Tier 1</span>
            <span className="kc-dot" />
            <span className="kc-protocol-text">Zero Stranger Protocol Active</span>
          </div>
          <h1>Student ID &amp; .edu Verification Queue</h1>
          <p className="kc-subtitle">
            Verify official university credentials before granting campus carpool access.
          </p>
        </div>
        <div className="kc-health-card">
          <div>
            <span className="kc-health-label">Approval Rate</span>
            <strong className="kc-health-value">{counts.passRate}% Passed</strong>
          </div>
          <div className="kc-health-icon">✓</div>
        </div>
      </div>

      <div className="kc-filter-bar">
        <div className="kc-tabs">
          <button
            type="button"
            className={`kc-tab ${status === 'pending' ? 'active' : ''}`}
            onClick={() => setStatus('pending')}
          >
            <span>Pending Review</span>
            <span className="kc-count">{formatNumber(counts.pending)}</span>
          </button>
          <button
            type="button"
            className={`kc-tab ${status === 'approved' ? 'active' : ''}`}
            onClick={() => setStatus('approved')}
          >
            <span>Approved</span>
            <span className="kc-count">{formatNumber(counts.approved)}</span>
          </button>
          <button
            type="button"
            className={`kc-tab ${status === 'declined' ? 'active' : ''}`}
            onClick={() => setStatus('declined')}
          >
            <span>Declined</span>
            <span className="kc-count danger">{formatNumber(counts.declined)}</span>
          </button>
          <button
            type="button"
            className={`kc-tab ${status === 'all' ? 'active' : ''}`}
            onClick={() => setStatus('all')}
          >
            <span>All Records</span>
            <span className="kc-count">{formatNumber(counts.total)}</span>
          </button>
        </div>

        <div className="kc-search-wrap">
          <input
            type="text"
            className="kc-search-input"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="Search student name, faculty, or .edu email..."
          />
        </div>
      </div>

      {toast && (
        <div className={`kc-toast ${toast.type === 'error' ? 'error' : 'success'}`}>
          <span>{toast.text}</span>
        </div>
      )}

      <div className="kc-workspace">
        <section className="kc-left-pane">
          <div className="kc-pane-title">
            <span>Incoming Submissions</span>
            <span className="kc-pane-count">{formatNumber(filteredRequests.length)} items</span>
          </div>
          <div className="kc-ticket-list">
            {filteredRequests.map((req) => {
              const isSelected = selected?.firebaseUid === req.firebaseUid;
              return (
                <article
                  key={`${req.firebaseUid}-${req.id || req.submittedAt}`}
                  className={`kc-ticket ${isSelected ? 'selected' : ''}`}
                  onClick={() => setSelected(req)}
                >
                  <div className="kc-ticket-top">
                    <div className="kc-ticket-user">
                      <div className="kc-avatar">{getInitials(req.fullName)}</div>
                      <div className="kc-ticket-identity">
                        <strong>{req.fullName}</strong>
                        <small>{req.faculty || formatUniversityName(req.university)}</small>
                      </div>
                    </div>
                    <span className={`kc-badge status-${req.status}`}>
                      {isSelected && req.status === 'pending' ? 'Reviewing now' : formatDisplayLabel(req.status)}
                    </span>
                  </div>
                  <div className="kc-ticket-meta">
                    <span>{req.universityEmail || req.email}</span>
                    <span>{req.accountType === 'staff' ? 'Staff' : 'Student'}</span>
                  </div>
                </article>
              );
            })}
            {!loading && filteredRequests.length === 0 && (
              <p className="kc-empty">No verification requests match this filter.</p>
            )}
          </div>
        </section>

        <section className="kc-right-pane">
          {selected ? (
            <>
              <div className="kc-dossier-card">
                <div className="kc-dossier-header">
                  <div className="kc-dossier-user">
                    {profilePhotoUrl ? (
                      <img
                        src={profilePhotoUrl}
                        alt={selected.fullName}
                        className="kc-profile-avatar"
                      />
                    ) : (
                      <div className="kc-profile-avatar placeholder">
                        {getInitials(selected.fullName)}
                      </div>
                    )}
                    <div>
                      <div className="kc-name-row">
                        <h2>{selected.fullName}</h2>
                        <span className={`kc-badge status-${selected.status}`}>
                          {formatDisplayLabel(selected.status)}
                        </span>
                      </div>
                      <p className="kc-dossier-sub">
                        {selected.faculty || 'Ibn Zohr University'} •{' '}
                        {formatUniversityName(selected.university)}
                      </p>
                      <div className="kc-email-chips">
                        <span>Login: {selected.email}</span>
                        {selected.universityEmail && (
                          <span className="edu">EDU: {selected.universityEmail}</span>
                        )}
                      </div>
                    </div>
                  </div>
                  <div className="kc-role-box">
                    <span className="kc-role-label">Account Type</span>
                    <span className="kc-role-pill">
                      {formatDisplayLabel(selected.accountType)}
                    </span>
                  </div>
                </div>

                <div className="kc-inspector-bar">
                  <span className="kc-inspector-title">
                    Secure Document Inspector
                    <span className="kc-viewer-tag">Private storage</span>
                  </span>
                  <div className="kc-zoom-controls">
                    <button type="button" onClick={() => setZoom((z) => Math.max(60, z - 20))}>
                      −
                    </button>
                    <span>{formatNumber(zoom)}%</span>
                    <button type="button" onClick={() => setZoom((z) => Math.min(180, z + 20))}>
                      +
                    </button>
                    <button type="button" onClick={() => setRotation((r) => (r + 90) % 360)}>
                      ↻
                    </button>
                  </div>
                </div>

                <div className="kc-document-canvas">
                  <div className="kc-watermark">
                    CONFIDENTIAL CAMPUS ADMIN • AUTHORIZED TRANSIT ACCESS ONLY
                  </div>
                  <div className="kc-doc-grid">
                    <div className="kc-doc-frame">
                      <div className="kc-doc-frame-head primary">
                        <span>University ID Card</span>
                      </div>
                      <div className="kc-doc-img-wrap">
                        {cardUrl ? (
                          <img
                            src={cardUrl}
                            alt={`Student card for ${selected.fullName}`}
                            style={{
                              transform: `scale(${zoom / 100}) rotate(${rotation}deg)`,
                            }}
                          />
                        ) : (
                          <span className="kc-doc-empty">Loading ID card...</span>
                        )}
                      </div>
                    </div>
                    <div className="kc-doc-frame">
                      <div className="kc-doc-frame-head secondary">
                        <span>Profile Photo</span>
                      </div>
                      <div className="kc-doc-img-wrap">
                        {profilePhotoUrl ? (
                          <img
                            src={profilePhotoUrl}
                            alt={`Profile photo for ${selected.fullName}`}
                          />
                        ) : (
                          <span className="kc-doc-empty">No profile photo uploaded</span>
                        )}
                      </div>
                    </div>
                  </div>
                </div>

                <div className="kc-reject-reasons">
                  <span className="kc-reasons-label">Quick Rejection Reasons:</span>
                  <div className="kc-reason-chips">
                    {QUICK_REASONS.map((item) => (
                      <button
                        key={item}
                        type="button"
                        className={`kc-chip ${reason === item ? 'active' : ''}`}
                        onClick={() => setReason(item)}
                      >
                        {item}
                      </button>
                    ))}
                  </div>
                </div>

                <label className="kc-reason-field">
                  Rejection Reason / Review Note
                  <textarea
                    value={reason}
                    onChange={(e) => setReason(e.target.value)}
                    placeholder="Explain why the card is rejected (required for Decline)..."
                  />
                </label>

                <div className="kc-decision-bar">
                  <button
                    type="button"
                    className="kc-btn-reject"
                    disabled={loading}
                    onClick={() => decide('DECLINED')}
                  >
                    ✕ Reject
                  </button>
                  <button
                    type="button"
                    className="kc-btn-approve"
                    disabled={loading}
                    onClick={() => decide('APPROVED')}
                  >
                    ✓ Approve &amp; Grant Access
                  </button>
                </div>
              </div>

              <div className="kc-audit-card">
                <h3>Ticket Audit Trail &amp; Verification Events</h3>
                {audits.length === 0 ? (
                  <p className="kc-empty">No audit events recorded yet.</p>
                ) : (
                  <ul className="kc-audit-list">
                    {audits.map((a) => (
                      <li key={a.id}>
                        <span className={`kc-badge status-${a.action.toLowerCase()}`}>
                          {formatDisplayLabel(a.action)}
                        </span>
                        <span className="kc-audit-reason">{a.reason || 'Action recorded'}</span>
                        <small>{formatDateTime(a.createdAt)}</small>
                      </li>
                    ))}
                  </ul>
                )}
              </div>
            </>
          ) : (
            <div className="kc-dossier-card">
              <p className="kc-empty">Select a submission on the left to inspect IDs and decide.</p>
            </div>
          )}
        </section>
      </div>
    </section>
  );
}
