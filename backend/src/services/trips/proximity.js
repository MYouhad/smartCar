function km(a, lat, lon) {
  if (lat == null || lon == null) return Infinity;
  const rad = Math.PI / 180;
  const h = Math.sin((a.latitude - lat) * rad / 2) ** 2 +
    Math.cos(a.latitude * rad) * Math.cos(lat * rad) *
    Math.sin((a.longitude - lon) * rad / 2) ** 2;
  return 12742 * Math.asin(Math.sqrt(Math.min(1, h)));
}

// Same distances for discovery and invitations.
function withinPickup(origin, trip) {
  return km(origin, trip.originLatitude, trip.originLongitude) <= 60;
}

function withinDestination(destination, trip) {
  if (trip.destinationLatitude == null || trip.destinationLongitude == null) {
    return Boolean(destination.name) &&
      trip.destination.toLowerCase().includes(destination.name.toLowerCase());
  }
  return km(destination, trip.destinationLatitude, trip.destinationLongitude) <= 2;
}

module.exports = { km, withinPickup, withinDestination };
