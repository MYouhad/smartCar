const DISPLAY_LABELS: Record<string, string> = {
  ALL: 'All',
  NOT_SUBMITTED: 'Not submitted',
  REQUIRES_RESUBMISSION: 'Resubmission required',
  ADMIN: 'Administrator',
  USER: 'User',
};

export function formatDisplayLabel(value: string) {
  const normalized = value.trim().replace(/[_-]+/g, ' ');
  return DISPLAY_LABELS[value.toUpperCase()] ??
    normalized.toLowerCase().replace(/\b[a-z]/g, (letter) => letter.toUpperCase());
}

export function formatUniversityName(value: string) {
  return value.replace(/^Université Ibn Zohr\b/, 'Ibn Zohr University');
}

export function formatNumber(value: number) {
  return value.toLocaleString('en-US');
}

export function formatDateTime(value: string | Date) {
  const date = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(date.getTime())) return '—';
  return new Intl.DateTimeFormat('en-US', {
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(date);
}
