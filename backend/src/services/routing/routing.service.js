const environment = require('../../config/environment');

const CACHE_TTL_MS = 30_000;
const CACHE_LIMIT = 200;
const REQUEST_TIMEOUT_MS = 5_000;
const cache = new Map();

function routingError(statusCode, message) {
  return Object.assign(new Error(message), { statusCode, publicMessage: message });
}

async function requestRoute(url, options) {
  // Route lookup is read-only. Retry once with a new timeout signal when the
  // provider times out or returns a temporary HTTP failure, before any DB write.
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const response = await (options.fetch || fetch)(url, {
        signal: AbortSignal.timeout(options.timeoutMs || REQUEST_TIMEOUT_MS),
        redirect: 'error',
      });
      if (response.ok) return response;
      if (response.status && response.status !== 429 && response.status < 500) break;
    } catch {
      // A fresh request can recover from a transient connection or timeout.
    }
  }
  throw routingError(503, 'Route calculation is temporarily unavailable. Please try again.');
}

function validCoordinate(value, min, max) {
  const number = Number(value);
  return Number.isFinite(number) && number >= min && number <= max;
}

function cacheKey(startLat, startLng, endLat, endLng) {
  return [startLat, startLng, endLat, endLng].map(Number).join(',');
}

async function directions({ startLat, startLng, endLat, endLng }, options = {}) {
  const coordinates = [startLat, startLng, endLat, endLng];
  if (!validCoordinate(startLat, -90, 90) || !validCoordinate(endLat, -90, 90) ||
      !validCoordinate(startLng, -180, 180) || !validCoordinate(endLng, -180, 180)) {
    throw routingError(400, 'Coordinates are invalid or outside their allowed range');
  }

  const key = cacheKey(...coordinates);
  const cached = cache.get(key);
  if (cached && cached.expiresAt > Date.now()) return cached.value;
  if (cached) cache.delete(key);

  const baseUrl = options.baseUrl || environment.osrmBaseUrl;
  let url;
  try {
    url = new URL(`/route/v1/driving/${Number(startLng)},${Number(startLat)};${Number(endLng)},${Number(endLat)}`, baseUrl);
  } catch {
    throw routingError(503, 'Routing service is unavailable');
  }
  url.search = new URLSearchParams({ overview: 'full', geometries: 'geojson', steps: 'false' }).toString();

  const response = await requestRoute(url, options);

  let body;
  try { body = await response.json(); } catch {
    throw routingError(502, 'Routing service returned an invalid response. Please try again.');
  }
  const route = body?.code === 'Ok' ? body.routes?.[0] : null;
  const points = route?.geometry?.coordinates;
  if (!route || !Number.isFinite(route.distance) || route.distance < 0 ||
      !Number.isFinite(route.duration) || route.duration < 0 ||
      !Array.isArray(points) || points.length < 2 ||
      !points.every((point) => Array.isArray(point) && point.length >= 2 &&
        Number.isFinite(point[0]) && Number.isFinite(point[1]) &&
        point[0] >= -180 && point[0] <= 180 && point[1] >= -90 && point[1] <= 90)) {
    throw routingError(body?.code === 'NoRoute' ? 404 : 502,
      body?.code === 'NoRoute' ? 'No drivable route was found' : 'Routing service returned an invalid route. Please try again.');
  }

  const normalized = {
    distanceMeters: route.distance,
    distanceKm: route.distance / 1000,
    durationSeconds: route.duration,
    durationMinutes: Math.ceil(route.duration / 60),
    geometry: { type: 'LineString', coordinates: points.map(([lng, lat]) => [lng, lat]) },
  };
  cache.set(key, { value: normalized, expiresAt: Date.now() + CACHE_TTL_MS });
  while (cache.size > CACHE_LIMIT) cache.delete(cache.keys().next().value);
  return normalized;
}

function clearCache() { cache.clear(); }

module.exports = { directions, clearCache, CACHE_TTL_MS, CACHE_LIMIT, REQUEST_TIMEOUT_MS };
