const routing = require('../routing/routing.service');

const MIN_MOVEMENT_METERS = 100;
const MIN_RECALCULATION_MS = 15_000;
const recentRoutes = new Map();

function distanceMeters(a, b) {
  const radians = (value) => value * Math.PI / 180;
  const dLat = radians(b.latitude - a.latitude);
  const dLng = radians(b.longitude - a.longitude);
  const lat1 = radians(a.latitude);
  const lat2 = radians(b.latitude);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLng / 2) ** 2;
  return 6371000 * 2 * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
}

async function routeEstimate(from, to) {
  if (!from || !to) return null;
  const key = `${to.latitude},${to.longitude}`;
  const previous = recentRoutes.get(key);
  const now = Date.now();
  if (previous && now - previous.calculatedAt < MIN_RECALCULATION_MS &&
      distanceMeters(from, previous.from) < MIN_MOVEMENT_METERS) return previous.route;
  try {
    const result = await routing.directions({
      startLat: from.latitude,
      startLng: from.longitude,
      endLat: to.latitude,
      endLng: to.longitude,
    });
    const route = {
      seconds: result.durationSeconds,
      meters: result.distanceMeters,
      points: result.geometry.coordinates,
    };
    recentRoutes.set(key, { from, route, calculatedAt: now });
    while (recentRoutes.size > 500) recentRoutes.delete(recentRoutes.keys().next().value);
    return route;
  } catch {
    return null;
  }
}

routeEstimate.clearCache = () => recentRoutes.clear();
routeEstimate.MIN_MOVEMENT_METERS = MIN_MOVEMENT_METERS;
routeEstimate.MIN_RECALCULATION_MS = MIN_RECALCULATION_MS;
module.exports = routeEstimate;
