const { Op, QueryTypes } = require('sequelize');
const fs = require('node:fs/promises');
const db = require('../../config/database');
const Match = require('../../models/ride-match');
const Booking = require('../../models/booking');
const Trip = require('../../models/trip');
const Vehicle = require('../../models/vehicle');
const Review = require('../../models/review');
const { User } = require('../authentication/authentication.service');
const repo = require('../../repositories/reservations/reservations.repository');
const { confirmedSeatCount, remainingSeats } = require('../../repositories/trips/trip-capacity');
const notify = require('./ride-notifications');

function fail(statusCode, publicMessage) {
  throw Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

function km(a, lat, lon) {
  if (lat == null || lon == null) return Infinity;
  const rad = Math.PI / 180;
  const h = Math.sin((a.latitude - lat) * rad / 2) ** 2 +
    Math.cos(a.latitude * rad) * Math.cos(lat * rad) *
    Math.sin((a.longitude - lon) * rad / 2) ** 2;
  return 12742 * Math.asin(Math.sqrt(Math.min(1, h)));
}

// Keep the same pickup radius, destination tolerance and UTC minute as PassengerSearch.
function compatible(q, trip) {
  const at = Date.parse(trip.departureAt);
  if (trip.status !== 'published' || !(at > Date.now()) ||
      trip.contributionDh == null || Number(trip.contributionDh) > q.price ||
      (q.departure && Math.floor(at / 60000) !== Math.floor(Date.parse(q.departure) / 60000)) ||
      km(q.origin, trip.originLatitude, trip.originLongitude) > 60) return false;
  return trip.destinationLatitude == null || trip.destinationLongitude == null
    ? trip.destination.toLowerCase().includes(q.destination.name.toLowerCase())
    : km(q.destination, trip.destinationLatitude, trip.destinationLongitude) <= 2;
}

const closed = m => ['accepted', 'expired', 'cancelled'].includes(m.status);
const expired = q => q.departure && Date.parse(q.departure) <= Date.now();
const summary = m => ({
  id: m.id, status: m.status, bookingId: m.bookingId,
  proposedPrice: m.itinerary.price, requestedSeats: m.itinerary.seats,
  proposedTotal: Number((m.itinerary.price * m.itinerary.seats).toFixed(2)),
});

// This check never reserves seats. Confirmation repeats the checks under lock.
async function preview(uid, requestId, offerId) {
  return repo.transaction(async transaction => {
    const passengerId = await repo.resolveVerifiedUserId(uid, transaction);
    const { match, booking, trip } = await repo.findTripAndBookingForUpdate(offerId, transaction);
    if (!match || match.id !== requestId || match.passengerId !== passengerId ||
        booking?.passengerId !== passengerId) fail(404, 'Offer not found');
    if (booking.status !== 'PENDING' || booking.driverPrice == null) fail(409, 'Offer unavailable');
    await validateReply(match, trip, booking, transaction);
    const confirmed = await Booking.findAll({ where: { tripId: trip.id, status: 'CONFIRMED' }, transaction });
    const seats = remainingSeats(trip.seats, confirmedSeatCount(confirmed));
    if (seats < booking.seatsBooked) fail(409, 'Offer unavailable');
    const driver = await trip.getDriver({ attributes: ['id', 'fullName'], transaction });
    const vehicle = await trip.getVehicle({ attributes: ['make', 'model', 'color'], transaction });
    return { id: booking.id, requestId, driver, vehicle, seats, requestedSeats: booking.seatsBooked,
      origin: trip.origin, destination: trip.destination, departure: trip.departureAt,
      price: Number(booking.driverPrice), total: Number((booking.driverPrice * booking.seatsBooked).toFixed(2)) };
  });
}
const group = m => ({ passengerId: m.passengerId, requestGroup: m.id });

async function submit(uid, id, itinerary) {
  const cents = Math.round(itinerary.distanceKm * 7 * 15.67);
  const proposed = Math.round(itinerary.price * 100);
  if (proposed < cents - 500 || proposed > cents + 1000) fail(400, 'Invalid fare adjustment');
  return repo.transaction(async transaction => {
    const passengerId = await repo.resolveVerifiedUserId(uid, transaction);
    const [m, created] = await Match.findOrCreate({ where: { id }, transaction,
      defaults: { passengerId, itinerary, status: 'pending' } });
    if (created && await Booking.findOne({ where: { requestGroup: id }, attributes: ['id'], transaction })) {
      fail(409, 'Request identifier already used');
    }
    if (m.passengerId !== passengerId) fail(404, 'Request not found');
    if (!require('node:util').isDeepStrictEqual(m.itinerary, itinerary)) fail(409, 'Request changed');
    return summary(m);
  });
}

async function validateReply(m, trip, booking, transaction) {
  if (closed(m) || expired(m.itinerary) || m.passengerId !== booking.passengerId ||
      booking.seatsBooked !== m.itinerary.seats || Number(booking.offeredPrice) !== m.itinerary.price ||
      !compatible(m.itinerary, trip) || !await Vehicle.findOne({
        where: { id: trip.vehicleId, ownerId: trip.driverId, verificationStatus: 'APPROVED' },
        transaction, lock: transaction.LOCK.UPDATE,
      }) || !await User.findOne({ where: { id: trip.driverId, status: { [Op.ne]: 'SUSPENDED' } },
        attributes: ['id'], transaction, lock: transaction.LOCK.UPDATE })) {
    fail(409, 'This ride is no longer available');
  }
}

async function finish(m, status, transaction) {
  await Booking.update({ status: 'CANCELLED' }, {
    where: { ...group(m), status: 'PENDING' }, transaction,
  });
  await m.update({ status }, { transaction });
  return summary(m);
}

async function candidates(m, transaction) {
  const q = m.itinerary;
  const when = { [Op.gt]: new Date() };
  if (q.departure) {
    const start = Math.floor(Date.parse(q.departure) / 60000) * 60000;
    when[Op.gte] = new Date(start);
    when[Op.lt] = new Date(start + 60000);
  }
  const rows = await Trip.findAll({
    where: { driverId: { [Op.ne]: m.passengerId }, status: 'published',
      departureAt: when, contributionDh: { [Op.lte]: q.price }, seats: { [Op.gte]: q.seats },
      originLatitude: { [Op.between]: [q.origin.latitude - .55, q.origin.latitude + .55] } },
    include: [
      { model: User, as: 'driver', attributes: ['id', 'fullName', 'universityVerified'],
        where: { status: { [Op.ne]: 'SUSPENDED' } } },
      { model: Vehicle, as: 'vehicle', attributes: ['make', 'model', 'color', 'verificationStatus', 'ownerId', 'vehicleType'],
        where: { verificationStatus: 'APPROVED' } },
      { model: Booking, as: 'bookings', attributes: ['seatsBooked', 'status'] },
    ], order: [['departureAt', 'ASC'], ['id', 'ASC']], transaction,
  });
  return rows.filter(t => compatible(q, t) && t.vehicle.ownerId === t.driverId &&
    remainingSeats(t.seats, confirmedSeatCount(t.bookings)) >= q.seats);
}

async function invite(m, trip, transaction) {
  const q = m.itinerary;
  const current = await repo.findTripForUpdate(trip.id, transaction);
  if (!current || !compatible(q, current) || current.driverId !== trip.driverId ||
      current.vehicleId !== trip.vehicleId ||
      await repo.findActiveBookingForPassenger(trip.id, m.passengerId, transaction)) return null;
  const confirmed = await Booking.findAll({ where: { tripId: trip.id, status: 'CONFIRMED' }, transaction });
  if (remainingSeats(current.seats, confirmedSeatCount(confirmed)) < q.seats) return null;
  const booking = await Booking.create({
    ...group(m), tripId: trip.id, seatsBooked: q.seats, offeredPrice: q.price, status: 'PENDING',
    pickupLatitude: q.origin.latitude, pickupLongitude: q.origin.longitude, pickupAddress: q.origin.name,
    destinationLatitude: q.destination.latitude, destinationLongitude: q.destination.longitude,
    destinationAddress: q.destination.name,
  }, { transaction });
  notify(transaction, trip.driverId, booking.id, 'request');
  return booking;
}

async function sync(uid, id, action, knownPhotos = []) {
  const result = await repo.transaction(async transaction => {
    const passengerId = await repo.resolveUserId(uid, transaction);
    const m = await Match.findOne({ where: { id, passengerId }, transaction, lock: transaction.LOCK.UPDATE });
    if (!m) fail(404, 'Request not found');
    if (closed(m)) return summary(m);
    if (action === 'cancel') return finish(m, 'cancelled', transaction);
    if (expired(m.itinerary)) return finish(m, 'expired', transaction);
    await repo.resolveVerifiedUserId(uid, transaction);
    const existing = await Booking.findAll({ where: group(m), transaction });
    const trips = await candidates(m, transaction);
    const prior = new Map(existing.map(b => [b.tripId, b]));
    const validIds = new Set(trips.map(t => t.id));
    for (const b of existing) {
      if (b.status === 'PENDING' && !validIds.has(b.tripId)) {
        await b.update({ status: 'CANCELLED' }, { transaction });
      }
    }
    const selected = new Map();
    for (const t of trips) {
      const b = prior.get(t.id);
      if (b?.status === 'PENDING') selected.set(t.driverId, [t, b]);
    }
    // At most six concurrent invitations, matching the existing alternatives limit.
    for (const t of trips) {
      if (selected.size >= 6) break;
      if (prior.has(t.id) || selected.has(t.driverId)) continue;
      const b = await invite(m, t, transaction);
      if (b) selected.set(t.driverId, [t, b]);
    }
    const offers = [];
    for (const [t, b] of selected.values()) {
      if (b.driverPrice == null) continue;
      const position = b.offerLocation;
      offers.push({ id: b.id, total: Number((b.driverPrice * b.seatsBooked).toFixed(2)), driver: t.driver.toJSON(), vehicle: t.vehicle.toJSON(),
        origin: t.origin, destination: t.destination, departure: t.departureAt,
        pickupKm: km(m.itinerary.origin, t.originLatitude, t.originLongitude),
        seats: remainingSeats(t.seats, confirmedSeatCount(t.bookings)), price: Number(b.driverPrice),
        location: position && Date.now() - position.at < 60000 &&
          km(m.itinerary.origin, position.latitude, position.longitude) <= 60 ? position : null });
    }
    const status = offers.length ? 'offers_received' : 'searching';
    if (m.status !== status) await m.update({ status }, { transaction });
    return { ...summary(m), invited: selected.size, offers };
  });
  await Promise.all((result.offers || []).map(o => enrich(o, knownPhotos)));
  return result;
}

async function enrich(offer, knownPhotos) {
  const reviews = await Review.findAll({ where: { revieweeId: offer.driver.id }, attributes: ['rating'] });
  offer.reviews = reviews.length;
  offer.rating = reviews.length ? (reviews.reduce((sum, r) => sum + r.rating, 0) / reviews.length).toFixed(1) : null;
  if (knownPhotos.includes(offer.id)) return;
  const [profile] = await db.query(
    "SELECT profile_photo_storage_path AS photo FROM university_verification_requests WHERE user_id = :id AND status = 'approved' ORDER BY created_at DESC LIMIT 1",
    { replacements: { id: offer.driver.id }, type: QueryTypes.SELECT });
  offer.photo = null;
  if (profile?.photo) {
    const bytes = await fs.readFile(profile.photo).catch(() => null);
    if (bytes) offer.photo = bytes.toString('base64');
  }
}

module.exports = { preview, submit, sync, compatible, validateReply };
