const environment = require('../../config/environment');

const CACHE_TTL_MS = 30_000;
const CACHE_LIMIT = 200;
const REQUEST_TIMEOUT_MS = 5_000;
const cache = new Map();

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
    const error = new Error('Coordinates are invalid or outside their allowed range');
    error.statusCode = 400;
    throw error;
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
    const error = new Error('Routing service is unavailable');
    error.statusCode = 503;
    throw error;
  }
  url.search = new URLSearchParams({ overview: 'full', geometries: 'geojson', steps: 'false' }).toString();

  let response;
  try {
    response = await (options.fetch || fetch)(url, {
      signal: AbortSignal.timeout(options.timeoutMs || REQUEST_TIMEOUT_MS),
      redirect: 'error',
    });
    if (!response.ok) throw new Error('OSRM returned a non-success status');
  } catch {
    const error = new Error('Routing service is temporarily unavailable');
    error.statusCode = 503;
    throw error;
  }

  let body;
  try { body = await response.json(); } catch {
    const error = new Error('Routing service returned an invalid response');
    error.statusCode = 502;
    throw error;
  }
  const route = body?.code === 'Ok' ? body.routes?.[0] : null;
  const points = route?.geometry?.coordinates;
  if (!route || !Number.isFinite(route.distance) || route.distance < 0 ||
      !Number.isFinite(route.duration) || route.duration < 0 ||
      !Array.isArray(points) || points.length < 2 ||
      !points.every((point) => Array.isArray(point) && point.length >= 2 &&
        Number.isFinite(point[0]) && Number.isFinite(point[1]) &&
        point[0] >= -180 && point[0] <= 180 && point[1] >= -90 && point[1] <= 90)) {
    const error = new Error(body?.code === 'NoRoute' ? 'No drivable route was found' : 'Routing service returned an invalid route');
    error.statusCode = body?.code === 'NoRoute' ? 404 : 502;
    throw error;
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
