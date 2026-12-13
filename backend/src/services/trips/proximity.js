function km(a, lat, lon) {
  if (!a || a.latitude == null || a.longitude == null || lat == null || lon == null) return Infinity;
  const rad = Math.PI / 180;
  const h = Math.sin((a.latitude - lat) * rad / 2) ** 2 +
    Math.cos(a.latitude * rad) * Math.cos(lat * rad) *
    Math.sin((a.longitude - lon) * rad / 2) ** 2;
  return 12742 * Math.asin(Math.sqrt(Math.min(1, h)));
}

function threshold(name, fallback) {
  const configured = Number(process.env[name]);
  return Number.isFinite(configured) && configured >= 0 ? configured : fallback;
}

const thresholds = {
  pickupRadiusKm: threshold('SMARTCAR_MATCH_PICKUP_RADIUS_KM', 60),
  destinationRadiusKm: threshold('SMARTCAR_MATCH_DESTINATION_RADIUS_KM', 2),
  routeDeviationKm: threshold('SMARTCAR_MATCH_ROUTE_DEVIATION_KM', 2),
  duplicateRadiusKm: threshold('SMARTCAR_DUPLICATE_REQUEST_RADIUS_KM', 1),
  duplicateDepartureWindowMinutes: threshold('SMARTCAR_DUPLICATE_REQUEST_WINDOW_MINUTES', 60),
};

function routePosition(point, trip) {
  const coordinates = [
    point?.latitude, point?.longitude,
    trip.originLatitude, trip.originLongitude,
    trip.destinationLatitude, trip.destinationLongitude,
  ];
  if (!coordinates.every(Number.isFinite)) return null;

  const radians = Math.PI / 180;
  const earthRadiusKm = 6371;
  const meanLatitude = (point.latitude + trip.originLatitude + trip.destinationLatitude) / 3 * radians;
  const x = longitude => longitude * radians * earthRadiusKm * Math.cos(meanLatitude);
  const y = latitude => latitude * radians * earthRadiusKm;
  const startX = x(trip.originLongitude);
  const startY = y(trip.originLatitude);
  const endX = x(trip.destinationLongitude);
  const endY = y(trip.destinationLatitude);
  const pointX = x(point.longitude);
  const pointY = y(point.latitude);
  const dx = endX - startX;
  const dy = endY - startY;
  const lengthSquared = dx * dx + dy * dy;
  const progress = lengthSquared === 0
    ? 0
    : Math.max(0, Math.min(1, ((pointX - startX) * dx + (pointY - startY) * dy) / lengthSquared));
  const nearestX = startX + progress * dx;
  const nearestY = startY + progress * dy;
  return {
    distanceKm: Math.hypot(pointX - nearestX, pointY - nearestY),
    progress,
  };
}

function routeCompatibility(origin, destination, trip) {
  const pickupDistanceKm = km(origin, trip.originLatitude, trip.originLongitude);
  const destinationDistanceKm = km(destination, trip.destinationLatitude, trip.destinationLongitude);
  const pickupPosition = routePosition(origin, trip);
  const destinationPosition = routePosition(destination, trip);
  const pickupNearRoute = pickupPosition?.distanceKm <= thresholds.routeDeviationKm;
  const destinationNearRoute = destinationPosition?.distanceKm <= thresholds.routeDeviationKm;
  const pickupCompatible = pickupDistanceKm <= thresholds.pickupRadiusKm || pickupNearRoute;

  let destinationMatch = 'route';
  let destinationCompatible = destinationNearRoute ||
    destinationDistanceKm <= thresholds.destinationRadiusKm;
  if (trip.destinationLatitude == null || trip.destinationLongitude == null) {
    destinationCompatible = Boolean(destination?.name) &&
      String(trip.destination || '').toLowerCase().includes(String(destination.name).toLowerCase());
    destinationMatch = 'name';
  } else if (destinationDistanceKm <= thresholds.destinationRadiusKm) {
    destinationMatch = 'destination';
  }

  const routeOrderCompatible = !pickupNearRoute || !destinationNearRoute ||
    pickupPosition.progress <= destinationPosition.progress + 0.02;
  if (!pickupCompatible || !destinationCompatible || !routeOrderCompatible) return null;

  return {
    pickupDistanceKm: Math.min(pickupDistanceKm, pickupPosition?.distanceKm ?? Infinity),
    destinationDistanceKm: Math.min(destinationDistanceKm, destinationPosition?.distanceKm ?? Infinity),
    destinationMatch,
  };
}

function withinPickup(origin, trip) {
  const position = routePosition(origin, trip);
  return km(origin, trip.originLatitude, trip.originLongitude) <= thresholds.pickupRadiusKm ||
    (position?.distanceKm ?? Infinity) <= thresholds.routeDeviationKm;
}

function withinDestination(destination, trip) {
  if (trip.destinationLatitude == null || trip.destinationLongitude == null) {
    return Boolean(destination.name) &&
      trip.destination.toLowerCase().includes(destination.name.toLowerCase());
  }
  const position = routePosition(destination, trip);
  return km(destination, trip.destinationLatitude, trip.destinationLongitude) <= thresholds.destinationRadiusKm ||
    (position?.distanceKm ?? Infinity) <= thresholds.routeDeviationKm;
}

module.exports = { km, routeCompatibility, thresholds, withinPickup, withinDestination };
