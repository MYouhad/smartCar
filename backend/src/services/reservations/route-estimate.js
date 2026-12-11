// Only use an operator-configured routing service. Never send pins to a public fallback.
async function routeEstimate(from, to, base = process.env.SMARTCAR_OSRM_URL) {
  if (!base || !from || !to) return null;
  const { latitude: a, longitude: b } = from;
  const { latitude: c, longitude: d } = to;
  if (![a,b,c,d].every(Number.isFinite)) return null;
  try {
    const url = new URL('/route/v1/driving/' + b + ',' + a + ';' + d + ',' + c, base);
    url.search = 'overview=simplified&geometries=geojson';
    const result = await fetch(url, { signal: AbortSignal.timeout(2000), redirect: 'error' });
    if (!result.ok) return null;
    const route = (await result.json()).routes?.[0];
    const points = route?.geometry?.coordinates;
    if (!Number.isFinite(route?.duration) || !Number.isFinite(route.distance) ||
        !Array.isArray(points) || points.length < 2 ||
        !points.every(p => Array.isArray(p) && p.length === 2 && p.every(Number.isFinite))) return null;
    return { seconds: route.duration, meters: route.distance, points };
  } catch {
    return null;
  }
}
module.exports = routeEstimate;
