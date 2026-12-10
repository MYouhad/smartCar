import { useEffect, useMemo, useRef, useState, type PointerEvent } from 'react';
import { formatNumber } from '../../../utils/display';

export type AnalyticsPeriod = '7d' | '30d' | '90d';
export type ActivityMetric = 'users' | 'trips' | 'bookings';

export type ActivityPoint = {
  date: string;
  users: number;
  trips: number;
  bookings: number;
};

type ActivityChartProps = {
  points: ActivityPoint[] | null;
  period: AnalyticsPeriod;
  metric: ActivityMetric;
  loading: boolean;
  error: string | null;
  onPeriodChange: (period: AnalyticsPeriod) => void;
  onMetricChange: (metric: ActivityMetric) => void;
  onRetry: () => void;
};

const METRICS: { key: ActivityMetric; label: string }[] = [
  { key: 'users', label: 'Members' },
  { key: 'trips', label: 'Trips' },
  { key: 'bookings', label: 'Bookings' },
];
const PERIODS: { key: AnalyticsPeriod; label: string }[] = [
  { key: '7d', label: '7 days' },
  { key: '30d', label: '30 days' },
  { key: '90d', label: '90 days' },
];

const HEIGHT = 238;
const PLOT = { left: 44, right: 12, top: 12, bottom: 34 };

function tickStep(maximum: number) {
  const rawStep = Math.max(1, maximum / 4);
  const magnitude = 10 ** Math.floor(Math.log10(rawStep));
  const scaled = rawStep / magnitude;
  const niceScaled = [1, 2, 5, 10].find((step) => step >= scaled) ?? 10;
  return Math.max(1, Math.ceil(niceScaled * magnitude));
}

function formatDate(value: string, period: AnalyticsPeriod) {
  const date = new Date(`${value}T00:00:00Z`);
  return new Intl.DateTimeFormat('en-US', period === '7d'
    ? { weekday: 'short', timeZone: 'UTC' }
    : { month: 'short', day: 'numeric', timeZone: 'UTC' }).format(date);
}

export default function ActivityChart({
  points,
  period,
  metric,
  loading,
  error,
  onPeriodChange,
  onMetricChange,
  onRetry,
}: ActivityChartProps) {
  const [hoverIndex, setHoverIndex] = useState<number | null>(null);
  const [width, setWidth] = useState(760);
  const svgRef = useRef<SVGSVGElement>(null);
  const values = useMemo(() => points?.map((point) => point[metric]) ?? [], [points, metric]);
  const total = values.reduce((sum, value) => sum + value, 0);
  const maximum = Math.max(0, ...values);
  const step = tickStep(maximum);
  const top = maximum === 0 ? step * 4 : (Math.floor(maximum / step) + 1) * step;
  const ticks = Array.from({ length: Math.floor(top / step) + 1 }, (_, index) => index * step);
  const plotWidth = width - PLOT.left - PLOT.right;
  const plotHeight = HEIGHT - PLOT.top - PLOT.bottom;
  const x = (index: number) => PLOT.left + (index * plotWidth) / Math.max(1, values.length - 1);
  const y = (value: number) => PLOT.top + plotHeight * (1 - value / top);
  const linePath = values
    .map((value, index) => `${index === 0 ? 'M' : 'L'} ${x(index).toFixed(1)} ${y(value).toFixed(1)}`)
    .join(' ');
  const labelIndices = values.length > 1
    ? Array.from(new Set([0, 0.25, 0.5, 0.75, 1].map((fraction) => Math.round((values.length - 1) * fraction))))
    : values.length ? [0] : [];
  const hasActivity = maximum > 0;
  const highlightedPoint = hoverIndex !== null ? points?.[hoverIndex] : null;
  const metricLabel = METRICS.find((item) => item.key === metric)?.label ?? 'Activity';

  useEffect(() => {
    const element = svgRef.current;
    if (!element) return undefined;
    const observer = new ResizeObserver(([entry]) => {
      setWidth(Math.max(320, Math.round(entry.contentRect.width)));
    });
    observer.observe(element);
    return () => observer.disconnect();
  }, []);

  function handlePointerMove(event: PointerEvent<SVGSVGElement>) {
    if (!values.length) return;
    const bounds = event.currentTarget.getBoundingClientRect();
    const pointerX = ((event.clientX - bounds.left) / bounds.width) * width;
    const nearest = Math.round(((pointerX - PLOT.left) / plotWidth) * (values.length - 1));
    setHoverIndex(Math.max(0, Math.min(values.length - 1, nearest)));
  }

  return (
    <section className="ops-panel ops-chart-panel" aria-labelledby="ops-analytics-title">
      <header className="ops-panel-heading ops-chart-heading">
        <div>
          <h2 id="ops-analytics-title">Activity analysis</h2>
          <p>Daily members, trips, and bookings from SmartCar records.</p>
        </div>
        <div className="ops-chart-periods" role="group" aria-label="Chart date range">
          {PERIODS.map((item) => (
            <button
              key={item.key}
              type="button"
              aria-pressed={period === item.key}
              disabled={loading}
              onClick={() => {
                setHoverIndex(null);
                onPeriodChange(item.key);
              }}
            >
              {item.label}
            </button>
          ))}
        </div>
      </header>

      <div className="ops-chart-toolbar" role="group" aria-label="Activity metric">
        {METRICS.map((item) => (
          <button
            key={item.key}
            type="button"
            aria-pressed={metric === item.key}
            onClick={() => {
              setHoverIndex(null);
              onMetricChange(item.key);
            }}
          >
            {item.label}
          </button>
        ))}
        <strong className="ops-chart-total">
          {loading || points === null ? '—' : formatNumber(total)}
          <span>{metricLabel.toLowerCase()} in period</span>
        </strong>
      </div>

      {error ? (
        <div className="ops-inline-error" role="alert">
          <span>{error}</span>
          <button type="button" onClick={onRetry}>Retry</button>
        </div>
      ) : loading && points === null ? (
        <p className="ops-state-message" aria-live="polite">Loading activity analysis…</p>
      ) : points && points.length > 0 ? (
        <>
          {!hasActivity && (
            <p className="ops-chart-empty" role="status">
              No {metricLabel.toLowerCase()} activity was recorded in this period.
            </p>
          )}
          <svg
            className="ops-chart"
            ref={svgRef}
            viewBox={`0 0 ${width} ${HEIGHT}`}
            preserveAspectRatio="none"
            role="img"
            aria-label={`${metricLabel} per day for the last ${period.slice(0, -1)} days. ${formatNumber(total)} total.`}
            onPointerMove={handlePointerMove}
            onPointerLeave={() => setHoverIndex(null)}
          >
            <title>{metricLabel} by day</title>
            <desc>Daily counts over the selected period. Total: {formatNumber(total)}.</desc>
            {ticks.map((value) => (
              <g key={value}>
                <line
                  x1={PLOT.left}
                  x2={width - PLOT.right}
                  y1={y(value)}
                  y2={y(value)}
                  className="ops-chart-grid"
                />
                <text x={PLOT.left - 10} y={y(value) + 4} textAnchor="end" className="ops-chart-axis">
                  {formatNumber(value)}
                </text>
              </g>
            ))}
            <line
              x1={PLOT.left}
              x2={width - PLOT.right}
              y1={HEIGHT - PLOT.bottom}
              y2={HEIGHT - PLOT.bottom}
              className="ops-chart-baseline"
            />
            <path d={linePath} className="ops-chart-line" />
            {labelIndices.map((index) => (
              <text
                key={index}
                x={x(index)}
                y={HEIGHT - 8}
                textAnchor={index === 0 ? 'start' : index === values.length - 1 ? 'end' : 'middle'}
                className="ops-chart-axis"
              >
                {formatDate(points[index].date, period)}
              </text>
            ))}
            {highlightedPoint && hoverIndex !== null && (
              <>
                <line
                  x1={x(hoverIndex)}
                  x2={x(hoverIndex)}
                  y1={PLOT.top}
                  y2={HEIGHT - PLOT.bottom}
                  className="ops-chart-cursor"
                />
                <circle
                  cx={x(hoverIndex)}
                  cy={y(highlightedPoint[metric])}
                  r="4"
                  className="ops-chart-point"
                />
              </>
            )}
          </svg>
          <div className="ops-chart-foot">
            <span className="ops-chart-legend"><span aria-hidden="true" />{metricLabel}</span>
            <output className="ops-chart-tooltip" aria-live="polite">
              {highlightedPoint
                ? `${formatDate(highlightedPoint.date, period)} · ${formatNumber(highlightedPoint[metric])} ${metricLabel.toLowerCase()}`
                : hasActivity ? 'Move over the chart to inspect a day' : 'Daily count'}
            </output>
          </div>
          <table className="ops-chart-sr-only">
            <caption>{metricLabel} counts by day for the selected period</caption>
            <thead><tr><th scope="col">Date</th><th scope="col">{metricLabel}</th></tr></thead>
            <tbody>
              {points.map((point) => (
                <tr key={point.date}>
                  <th scope="row">{formatDate(point.date, period)}</th>
                  <td>{point[metric]}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </>
      ) : (
        <p className="ops-state-message">No activity data is available for this period.</p>
      )}
    </section>
  );
}
