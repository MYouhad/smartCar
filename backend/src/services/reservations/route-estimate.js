const routing = require('../routing/routing.service');

async function routeEstimate(from, to) {
  if (!from || !to) return null;
  try {
    const result = await routing.directions({
      startLat: from.latitude,
      startLng: from.longitude,
      endLat: to.latitude,
      endLng: to.longitude,
    });
    return {
      seconds: result.durationSeconds,
      meters: result.distanceMeters,
      points: result.geometry.coordinates,
    };
  } catch {
    return null;
  }
}
module.exports = routeEstimate;
