const Trip = require('../models/trip');
const Booking = require('../models/booking');
const LiveTripLocation = require('../models/live-trip-location');
const { findOwnerId } = require('./driver-owner');

const LOCATION_MAX_AGE_MS = 60_000;

function validCoordinates(latitude, longitude) {
  return Number.isFinite(latitude) && Number.isFinite(longitude) &&
    latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180;
}

async function canPublish(firebaseUid, tripId) {
  const driverId = await findOwnerId(firebaseUid);
  if (!driverId) return false;
  const trip = await Trip.findOne({ where: { id: tripId, driverId, status: 'in_progress' }, attributes: ['id'] });
  if (!trip) return false;
  return true;
}

async function canView(firebaseUid, tripId) {
  const userId = await findOwnerId(firebaseUid);
  if (!userId) return false;
  const trip = await Trip.findOne({ where: { id: tripId, status: 'in_progress' }, attributes: ['id', 'driverId'] });
  if (!trip) return false;
  if (trip.driverId === userId) return true;
  return Boolean(await Booking.findOne({ where: { tripId, passengerId: userId, status: 'CONFIRMED' }, attributes: ['id'] }));
}

async function save(tripId, latitude, longitude) {
  if (!validCoordinates(latitude, longitude)) {
    throw Object.assign(new Error('Invalid geographic coordinates'), { statusCode: 400 });
  }
  const values = { tripId, latitude, longitude, updatedAt: new Date() };
  await LiveTripLocation.upsert(values);
  return values;
}

async function latest(tripId, now = Date.now()) {
  const location = await LiveTripLocation.findByPk(tripId);
  if (!location) return null;
  if (now - new Date(location.updatedAt).getTime() > LOCATION_MAX_AGE_MS) {
    await location.destroy();
    return null;
  }
  return { tripId, latitude: location.latitude, longitude: location.longitude, updatedAt: location.updatedAt };
}

module.exports = { canPublish, canView, save, latest, validCoordinates, LOCATION_MAX_AGE_MS };
