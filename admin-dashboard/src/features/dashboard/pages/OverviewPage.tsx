import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import axios from 'axios';
import { api } from '../../../services/api';
import {
  formatDisplayLabel,
  formatNumber,
  formatUniversityName,
} from '../../../utils/display';
import ActivityChart, {
  type ActivityMetric,
  type ActivityPoint,
  type AnalyticsPeriod,
} from './ActivityChart';
import './overview.css';

type OverviewStats = {
  users: {
    total: number;
    active: number;
    pending: number;
    suspended: number;
  };
  verifications: {
    total: number;
    pending: number;
    approved: number;
    declined: number;
  };
  vehicles: {
    total: number;
    pending: number;
    approved: number;
    rejected: number;
  };
  trips: {
    total: number;
    published: number;
    inProgress: number;
    completed: number;
    cancelled: number;
  };
  bookings: {
    total: number;
  };
};

type ActivityAnalytics = {
  period: AnalyticsPeriod;
  points: ActivityPoint[];
};

type VerificationRequest = {
  firebaseUid: string;
  fullName: string;
  email: string;
  accountType: string;
  university: string;
  universityEmail: string | null;
  faculty: string | null;
  submittedAt: string | null;
};

type ActivityLog = {
  id: string;
  action: string;
  reason: string | null;
  createdAt: string;
  targetUser: {
    fullName: string;
    email: string;
  } | null;
  actorUser: {
    fullName: string;
    email: string;
  } | null;
};

function initials(name: string) {
  return name
    .trim()
    .split(/\s+/)
    .slice(0, 2)
    .map((part) => part[0]?.toUpperCase() ?? '')
    .join('');
}

function formatDate(value: string | null) {
  if (!value) return '—';
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '—';
  return new Intl.DateTimeFormat('en-US', {
    dateStyle: 'medium',
  }).format(date);
}

function formatTime(value: string) {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '—';
  return new Intl.DateTimeFormat('en-US', {
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(date);
}

function readableAction(action: string) {
  return formatDisplayLabel(action);
}

export default function OverviewPage() {
  const [summary, setSummary] = useState<OverviewStats | null>(null);
  const [pendingRequests, setPendingRequests] = useState<VerificationRequest[] | null>(null);
  const [activity, setActivity] = useState<ActivityLog[] | null>(null);
  const [analytics, setAnalytics] = useState<ActivityAnalytics | null>(null);
  const [analyticsPeriod, setAnalyticsPeriod] = useState<AnalyticsPeriod>('30d');
  const [activityMetric, setActivityMetric] = useState<ActivityMetric>('users');
  const [analyticsLoading, setAnalyticsLoading] = useState(false);
  const [summaryError, setSummaryError] = useState<string | null>(null);
  const [queueError, setQueueError] = useState<string | null>(null);
  const [activityError, setActivityError] = useState<string | null>(null);
  const [analyticsError, setAnalyticsError] = useState<string | null>(null);
  const [actionMessage, setActionMessage] = useState<{ type: 'success' | 'error'; text: string } | null>(
    null,
  );
  const [busyUid, setBusyUid] = useState<string | null>(null);
  const [refreshing, setRefreshing] = useState(false);
  const [lastUpdated, setLastUpdated] = useState<Date | null>(null);
  const analyticsRequest = useRef(0);

  async function loadSummary() {
    setSummaryError(null);
    try {
      const response = await api.get<OverviewStats>('/admin/overview');
      setSummary(response.data);
      setLastUpdated(new Date());
    } catch {
      setSummaryError('Could not load operations metrics.');
    }
  }

  async function loadQueue() {
    setQueueError(null);
    try {
      const response = await api.get<{ requests: VerificationRequest[] }>(
        '/verification/admin/requests',
        { params: { status: 'pending' } },
      );
      setPendingRequests(response.data.requests);
    } catch {
      setQueueError('Could not load university reviews.');
    }
  }

  async function loadActivity() {
    setActivityError(null);
    try {
      const response = await api.get<{ logs: ActivityLog[] }>('/admin/activity-logs', {
        params: { limit: 5 },
      });
      setActivity(response.data.logs);
    } catch {
      setActivityError('Could not load recent admin activity.');
    }
  }

  async function loadAnalytics(period: AnalyticsPeriod) {
    const requestId = analyticsRequest.current + 1;
    analyticsRequest.current = requestId;
    setAnalyticsLoading(true);
    setAnalyticsError(null);
    setAnalytics(null);
    try {
      const response = await api.get<ActivityAnalytics>('/admin/analytics', { params: { period } });
      if (requestId === analyticsRequest.current) setAnalytics(response.data);
    } catch (error) {
      if (requestId === analyticsRequest.current) {
        const status = axios.isAxiosError(error) ? error.response?.status : undefined;
        setAnalyticsError(
          status === 404
            ? 'The analytics endpoint is missing from this backend. Restart or deploy the updated backend.'
            : status !== undefined && status >= 500
              ? 'The backend could not read activity data from the database. Check the backend logs and database connection.'
              : !axios.isAxiosError(error) || !error.response
                ? 'Could not reach the backend to load activity analysis.'
                : 'Could not load activity analysis. Check administrator access and try again.',
        );
      }
    } finally {
      if (requestId === analyticsRequest.current) setAnalyticsLoading(false);
    }
  }

  async function refreshOverview() {
    setRefreshing(true);
    try {
      await Promise.all([loadSummary(), loadQueue(), loadActivity(), loadAnalytics(analyticsPeriod)]);
    } finally {
      setRefreshing(false);
    }
  }

  useEffect(() => {
    void refreshOverview();
  }, []);

  function changeAnalyticsPeriod(period: AnalyticsPeriod) {
    setAnalyticsPeriod(period);
    void loadAnalytics(period);
  }

  async function approveRequest(request: VerificationRequest) {
    setBusyUid(request.firebaseUid);
    setActionMessage(null);
    try {
      await api.post(`/verification/admin/requests/${request.firebaseUid}/decision`, {
        decision: 'APPROVED',
      });
      setActionMessage({
        type: 'success',
        text: `${request.fullName} is approved for university access.`,
      });
      await Promise.all([loadSummary(), loadQueue(), loadActivity()]);
    } catch {
      setActionMessage({
        type: 'error',
        text: `Could not approve ${request.fullName}. The review is still in the queue.`,
      });
    } finally {
      setBusyUid(null);
    }
  }

  const metrics = [
    {
      label: 'Members',
      value: summary?.users.total,
      note: summary ? `${summary.users.active} active accounts` : 'Current accounts',
      to: '/users',
    },
    {
      label: 'University reviews',
      value: summary?.verifications.pending,
      note: summary
        ? `${summary.verifications.approved} approved · ${summary.verifications.declined} declined`
        : 'Waiting for review data',
      to: '/verification',
    },
    {
      label: 'Vehicles to review',
      value: summary?.vehicles.pending,
      note: summary
        ? `${summary.vehicles.approved} approved · ${summary.vehicles.rejected} rejected`
        : 'Waiting for fleet data',
      to: '/vehicles',
    },
    {
      label: 'Trips in progress',
      value: summary?.trips.inProgress,
      note: summary ? `${summary.trips.published} published trips` : 'Waiting for trip data',
      to: '/trips',
    },
  ];

  return (
    <div className="ops-page">
      <header className="ops-heading">
        <div>
          <h1>Campus operations</h1>
          <p>Identity and vehicle checks keep university rides accountable.</p>
        </div>
        <div className="ops-heading-tools">
          <span className="ops-updated">
            {lastUpdated
              ? `Updated ${new Intl.DateTimeFormat('en-US', {
                  timeStyle: 'short',
                }).format(lastUpdated)}`
              : 'Awaiting data'}
          </span>
          <button
            type="button"
            className="ops-refresh"
            onClick={() => void refreshOverview()}
            disabled={refreshing}
          >
            {refreshing ? 'Refreshing…' : 'Refresh'}
          </button>
        </div>
      </header>

      {actionMessage && (
        <div
          className={`ops-message ${actionMessage.type}`}
          role={actionMessage.type === 'error' ? 'alert' : 'status'}
        >
          <span>{actionMessage.text}</span>
          <button type="button" onClick={() => setActionMessage(null)}>
            Dismiss
          </button>
        </div>
      )}

      <section className="ops-metric-strip" aria-label="SmartCar operations metrics">
        {metrics.map((metric) => (
          <Link className="ops-metric" to={metric.to} key={metric.label}>
            <span className="ops-metric-label">{metric.label}</span>
            <strong className="ops-metric-value">
              {metric.value === undefined ? '—' : formatNumber(metric.value)}
            </strong>
            <span className="ops-metric-note">{metric.note}</span>
          </Link>
        ))}
      </section>

      <div className="ops-main-grid">
        <div className="ops-primary-stack">
          <section className="ops-panel ops-review-panel" aria-labelledby="ops-review-title">
            <header className="ops-panel-heading">
              <div>
                <h2 id="ops-review-title">University review queue</h2>
                <p>Approve verified students and staff before they join campus rides.</p>
              </div>
              <Link to="/verification" className="ops-text-link">
                Open queue
              </Link>
            </header>

            {queueError ? (
              <div className="ops-inline-error" role="alert">
                <span>{queueError}</span>
                <button type="button" onClick={() => void loadQueue()}>
                  Retry
                </button>
              </div>
            ) : pendingRequests === null ? (
              <p className="ops-state-message" aria-live="polite">
                Loading university reviews…
              </p>
            ) : pendingRequests.length === 0 ? (
              <p className="ops-state-message">No university reviews are waiting for a decision.</p>
            ) : (
              <ul className="ops-review-list">
                {pendingRequests.slice(0, 4).map((request) => (
                  <li className="ops-review-row" key={request.firebaseUid}>
                    <span className="ops-avatar" aria-hidden="true">
                      {initials(request.fullName)}
                    </span>
                    <span className="ops-review-person">
                      <strong>{request.fullName}</strong>
                      <span>{request.universityEmail || request.email}</span>
                    </span>
                    <span className="ops-review-campus">
                      <strong>{formatUniversityName(request.university)}</strong>
                      <span>{request.faculty || formatDisplayLabel(request.accountType)}</span>
                    </span>
                    <time className="ops-review-date" dateTime={request.submittedAt ?? undefined}>
                      {formatDate(request.submittedAt)}
                    </time>
                    <button
                      type="button"
                      className="ops-approve"
                      disabled={refreshing || busyUid !== null}
                      onClick={() => void approveRequest(request)}
                    >
                      {busyUid === request.firebaseUid ? 'Approving…' : 'Approve'}
                    </button>
                  </li>
                ))}
              </ul>
            )}

            {pendingRequests && pendingRequests.length > 4 && (
              <Link to="/verification" className="ops-list-footer">
                View all {formatNumber(pendingRequests.length)} pending reviews
              </Link>
            )}
          </section>

          <ActivityChart
            points={analytics?.points ?? null}
            period={analyticsPeriod}
            metric={activityMetric}
            loading={analyticsLoading}
            error={analyticsError}
            onPeriodChange={changeAnalyticsPeriod}
            onMetricChange={setActivityMetric}
            onRetry={() => void loadAnalytics(analyticsPeriod)}
          />
        </div>

        <div className="ops-side-stack">
          <section className="ops-panel ops-fleet-panel" aria-labelledby="ops-fleet-title">
            <header className="ops-panel-heading">
              <div>
                <h2 id="ops-fleet-title">Vehicle approvals</h2>
                <p>Only approved vehicles can publish trips.</p>
              </div>
              <Link to="/vehicles" className="ops-text-link">
                Fleet
              </Link>
            </header>
            {summaryError ? (
              <div className="ops-inline-error" role="alert">
                <span>{summaryError}</span>
                <button type="button" onClick={() => void loadSummary()}>
                  Retry
                </button>
              </div>
            ) : summary ? (
              <div className="ops-fleet-count">
                <strong>{formatNumber(summary.vehicles.pending)}</strong>
                <span>vehicles awaiting review</span>
              </div>
            ) : (
              <p className="ops-state-message">Loading fleet status…</p>
            )}
          </section>

          <section className="ops-panel ops-trip-panel" aria-labelledby="ops-trips-title">
            <header className="ops-panel-heading">
              <div>
                <h2 id="ops-trips-title">Trip operations</h2>
                <p>Current trip status from the SmartCar network.</p>
              </div>
              <Link to="/trips" className="ops-text-link">
                Trips
              </Link>
            </header>
            {summaryError ? (
              <p className="ops-state-message">Trip status is unavailable.</p>
            ) : summary ? (
              <dl className="ops-trip-stats">
                <div>
                  <dt>Published</dt>
                  <dd>{formatNumber(summary.trips.published)}</dd>
                </div>
                <div>
                  <dt>In progress</dt>
                  <dd>{formatNumber(summary.trips.inProgress)}</dd>
                </div>
                <div>
                  <dt>Completed</dt>
                  <dd>{formatNumber(summary.trips.completed)}</dd>
                </div>
              </dl>
            ) : (
              <p className="ops-state-message">Loading trip status…</p>
            )}
          </section>
        </div>
      </div>

      <section className="ops-panel ops-activity-panel" aria-labelledby="ops-activity-title">
        <header className="ops-panel-heading">
          <div>
            <h2 id="ops-activity-title">Recent admin activity</h2>
            <p>Latest identity and access decisions recorded in the audit trail.</p>
          </div>
          <Link to="/activity-logs" className="ops-text-link">
            View audit log
          </Link>
        </header>

        {activityError ? (
          <div className="ops-inline-error" role="alert">
            <span>{activityError}</span>
            <button type="button" onClick={() => void loadActivity()}>
              Retry
            </button>
          </div>
        ) : activity === null ? (
          <p className="ops-state-message">Loading admin activity…</p>
        ) : activity.length === 0 ? (
          <p className="ops-state-message">No admin actions have been recorded yet.</p>
        ) : (
          <ul className="ops-activity-list">
            {activity.map((item) => (
              <li className="ops-activity-row" key={item.id}>
                <span className={`ops-activity-mark action-${item.action.toLowerCase()}`} aria-hidden="true" />
                <span className="ops-activity-description">
                  <strong>{item.targetUser?.fullName ?? 'Unknown account'}</strong>
                  <span>
                    {readableAction(item.action)}
                    {item.reason ? ` · ${item.reason}` : ''}
                  </span>
                </span>
                <span className="ops-activity-actor">
                  {item.actorUser?.fullName ?? item.actorUser?.email ?? 'Admin action'}
                </span>
                <time dateTime={item.createdAt}>{formatTime(item.createdAt)}</time>
              </li>
            ))}
          </ul>
        )}
      </section>
    </div>
  );
}
