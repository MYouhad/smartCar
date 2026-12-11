const Trip = require('../models/trip');
const Booking = require('../models/booking');
const LiveTripLocation = require('../models/live-trip-location');
const sequelize = require('../config/database');
const { findOwnerId } = require('./driver-owner');

const LOCATION_MAX_AGE_MS = 60_000;
const CLEANUP_BATCH_SIZE = 100;

async function terminate(tripId, transaction) {
  if (!tripId) return 0;
  return LiveTripLocation.destroy({ where: { tripId }, transaction });
}

async function deleteExpired(now = new Date(), limit = CLEANUP_BATCH_SIZE) {
  const { Op } = require('sequelize');
  const cutoff = new Date(now.getTime() - LOCATION_MAX_AGE_MS);
  const rows = await LiveTripLocation.findAll({
    attributes: ['tripId'], where: { updatedAt: { [Op.lt]: cutoff } },
    order: [['updatedAt', 'ASC']], limit: Math.min(Math.max(0, limit), CLEANUP_BATCH_SIZE),
  });
  if (!rows.length) return 0;
  return LiveTripLocation.destroy({
    where: {
      tripId: { [Op.in]: rows.map((row) => row.tripId) },
      updatedAt: { [Op.lt]: cutoff },
    },
  });
}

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

async function publish(firebaseUid, tripId, latitude, longitude) {
  if (!validCoordinates(latitude, longitude)) {
    throw Object.assign(new Error('Invalid geographic coordinates'), { statusCode: 400 });
  }
  const driverId = await findOwnerId(firebaseUid);
  if (!driverId) return null;
  return sequelize.transaction(async (transaction) => {
    const trip = await Trip.findOne({
      where: { id: tripId, driverId, status: 'in_progress' },
      attributes: ['id'], transaction, lock: transaction.LOCK.UPDATE,
    });
    if (!trip) return null;
    const values = { tripId, latitude, longitude, updatedAt: new Date() };
    await LiveTripLocation.upsert(values, { transaction });
    return values;
  });
}

async function latest(tripId, now = Date.now()) {
  const location = await LiveTripLocation.findByPk(tripId);
  if (!location) return null;
  const cutoff = new Date(now - LOCATION_MAX_AGE_MS);
  if (new Date(location.updatedAt).getTime() < cutoff.getTime()) {
    // A publisher may refresh the row after findByPk. Delete only if the
    // persisted timestamp is still stale at deletion time.
    const { Op } = require('sequelize');
    await LiveTripLocation.destroy({
      where: { tripId, updatedAt: { [Op.lt]: cutoff } },
    });
    return null;
  }
  return { tripId, latitude: location.latitude, longitude: location.longitude, updatedAt: location.updatedAt };
}

module.exports = { canPublish, canView, save, publish, latest, terminate, deleteExpired, validCoordinates, LOCATION_MAX_AGE_MS, CLEANUP_BATCH_SIZE };
