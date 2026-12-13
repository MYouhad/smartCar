const { Op } = require('sequelize');
const Match = require('../../models/ride-match');
const Offer = require('../../models/driver-offer');
const Trip = require('../../models/trip');
const Vehicle = require('../../models/vehicle');
const Booking = require('../../models/booking');
const { User } = require('../authentication/authentication.service');
const repo = require('../../repositories/reservations/reservations.repository');
const photo = require('../trips/driver-photo');
const matching = require('./matching');

function fail(statusCode, publicMessage) {
  throw Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

const verified = { universityVerified: true, status: { [Op.ne]: 'SUSPENDED' } };
const driverCriteria = { ...verified, activeMode: 'DRIVER', driverProfile: { [Op.ne]: null } };
const vehicleFields = ['id', 'make', 'model', 'color', 'vehicleType', 'passengerCapacity', 'verificationStatus'];
const userFields = ['id', 'fullName', 'universityVerified'];
const open = m => m.status === 'OPEN' && m.requestedDeparture.getTime() > Date.now();

async function actor(uid, driver, transaction) {
  const user = await User.findOne({ where: { firebaseUid: uid,
    ...(driver ? driverCriteria : { ...verified, activeMode: 'PASSENGER' }) },
    attributes: userFields, transaction });
  if (!user) fail(403, 'Verified account and correct mode required');
  return user;
}

async function eligibleVehicles(driverId, seats, transaction) {
  return Vehicle.findAll({ where: { ownerId: driverId, verificationStatus: 'APPROVED',
    passengerCapacity: { [Op.gte]: seats } }, attributes: vehicleFields, transaction });
}

function notify(userId, event, requestId, title, body, key = requestId) {
  return require('../notifications/push-notification.service').createForUser(userId, {
    title, body, data: { event, requestId }, dedupeKey: 'open:' + event + ':' + key,
  });
}

function afterCommit(tx, task) {
  tx.afterCommit(() => {
    Promise.resolve().then(task).catch(error => console.warn('Request notification failed', error.name));
  });
}

async function announce(m) {
  const vehicles = await Vehicle.findAll({ attributes: ['ownerId'], where: {
    verificationStatus: 'APPROVED', passengerCapacity: { [Op.gte]: m.itinerary.seats },
    ownerId: { [Op.ne]: m.passengerId },
  }, group: ['owner_id'] });
  const drivers = await User.findAll({ attributes: ['id'], where: {
    ...driverCriteria, id: vehicles.map(v => v.ownerId),
  } });
  await Promise.all(drivers.map(d => notify(d.id, 'request_open', m.id,
    'New passenger request', 'View pickup, departure and fare in Driver requests.')));
}

function overview(m) {
  const { points, ...summary } = m.itinerary;
  return { ...summary, id: m.id, bookingId: m.bookingId,
    status: m.status === 'OPEN' && !open(m) ? 'EXPIRED' : m.status };
}

async function submit(uid, id, itinerary) {
  matching.validateBudget(itinerary);
  if (Date.parse(itinerary.departure) <= Date.now()) fail(400, 'Choose a future departure');
  if (itinerary.origin.latitude === itinerary.destination.latitude &&
      itinerary.origin.longitude === itinerary.destination.longitude) fail(400, 'Choose different locations');
  return repo.transaction(async transaction => {
    const passenger = await actor(uid, false, transaction);
    const [m, created] = await Match.findOrCreate({ where: { id }, transaction,
      defaults: { passengerId: passenger.id, itinerary, requestedDeparture: itinerary.departure, status: 'OPEN' } });
    if (!m.requestedDeparture || passenger.id !== m.passengerId) fail(404, 'Request not found');
    if (!require('node:util').isDeepStrictEqual(m.itinerary, itinerary)) fail(409, 'Request changed');
    if (created) {
      if (await Booking.findOne({ where: { requestGroup: id }, transaction })) fail(409, 'Identifier in use');
      afterCommit(transaction, () => announce(m));
    }
    return overview(m);
  });
}

async function list(uid, driver) {
  const user = await actor(uid, driver);
  const vehicles = driver ? await eligibleVehicles(user.id, 1) : [];
  const rows = await Match.findAll({
    where: driver ? { status: 'OPEN', passengerId: { [Op.ne]: user.id },
      requestedDeparture: { [Op.gt]: new Date() } }
      : { passengerId: user.id, requestedDeparture: { [Op.ne]: null } },
    include: [{ model: Offer, as: 'offers', required: false, attributes: ['id', 'price', 'status'],
      where: driver ? { driverId: user.id } : { status: 'PENDING' } }],
    order: driver ? [['requestedDeparture', 'ASC']] : [['createdAt', 'DESC']],
  });
  if (!driver) return rows.map(m => ({ ...overview(m), offerCount: open(m) ? m.offers.length : 0 }));
  const available = rows.filter(m => vehicles.some(v => v.passengerCapacity >= m.itinerary.seats));
  const owners = await User.findAll({ attributes: userFields,
    where: { ...verified, id: [...new Set(available.map(m => m.passengerId))] } });
  const profiles = new Map(owners.map(u => [u.id, u]));
  return available.filter(m => profiles.has(m.passengerId)).map(m => ({
    ...overview(m), passenger: profiles.get(m.passengerId), myOffer: m.offers[0] || null,
    vehicles: vehicles.filter(v => v.passengerCapacity >= m.itinerary.seats),
  }));
}

async function get(uid, id, driver) {
  const user = await actor(uid, driver);
  const m = await Match.findByPk(id);
  if (!m?.requestedDeparture || (driver ? m.passengerId === user.id : m.passengerId !== user.id)) {
    fail(404, 'Request not found');
  }
  if (driver) {
    if (!open(m)) fail(409, 'Request closed');
    const vehicles = await eligibleVehicles(user.id, m.itinerary.seats);
    const passenger = await User.findOne({ attributes: userFields, where: { id: m.passengerId, ...verified } });
    if (!vehicles.length || !passenger) fail(403, 'No eligible vehicle or passenger');
    const myOffer = await Offer.findOne({ where: { requestId: id, driverId: user.id } });
    return { ...overview(m), itinerary: m.itinerary, passenger, vehicles, myOffer };
  }
  return { ...overview(m), itinerary: m.itinerary };
}

function offerDetails(m, o, driver, vehicle) {
  const q = m.itinerary;
  return { id: o.id, driver, vehicle, seats: vehicle.passengerCapacity,
    price: Number(o.price), total: Number((o.price * q.seats).toFixed(2)),
    requestedSeats: q.seats, origin: q.origin.name, destination: q.destination.name,
    departure: m.requestedDeparture };
}

async function refresh(uid, id, knownPhotos = []) {
  const m = await get(uid, id, false);
  const offers = [];
  if (m.status === 'OPEN' || m.status === 'ACCEPTED') {
    const won = m.status === 'ACCEPTED';
    const rows = await Offer.findAll({
      where: { requestId: id, status: won ? 'ACCEPTED' : 'PENDING' },
      include: [
        { model: User, as: 'driver', attributes: userFields, required: true, where: won ? {} : driverCriteria },
        { model: Vehicle, as: 'vehicle', attributes: vehicleFields, required: true,
          where: won ? {} : { verificationStatus: 'APPROVED', passengerCapacity: { [Op.gte]: m.seats } } },
      ], order: [['createdAt', 'ASC']],
    });
    for (const row of rows) offers.push(offerDetails(m, row, row.driver, row.vehicle));
    await Promise.all(offers.map(o => matching.enrich(o, knownPhotos)));
  }
  return { id, status: m.status, bookingId: m.bookingId, proposedPrice: m.price, requestedSeats: m.seats,
    proposedTotal: Number((m.price * m.seats).toFixed(2)), offers: m.status === 'OPEN' ? offers : [],
    winner: m.status === 'ACCEPTED' ? offers[0] : null };
}

// The request lock precedes all offer decisions. Recheck the vehicle and driver at assignment.
async function validateDriver(m, driverId, vehicleId, transaction) {
  const lock = transaction.LOCK.UPDATE;
  const driver = await User.findOne({ where: { id: driverId, ...driverCriteria },
    attributes: userFields, transaction, lock });
  const vehicle = await Vehicle.findOne({ where: { id: vehicleId, ownerId: driverId,
    verificationStatus: 'APPROVED', passengerCapacity: { [Op.gte]: m.itinerary.seats } },
    attributes: vehicleFields, transaction, lock });
  if (!driver || !vehicle || driverId === m.passengerId) fail(409, 'Driver or vehicle unavailable');
  const minute = Math.floor(m.requestedDeparture.getTime() / 60000) * 60000;
  const occupied = await Trip.findOne({ where: { driverId, status: ['published', 'in_progress'],
    departureAt: { [Op.gte]: new Date(minute), [Op.lt]: new Date(minute + 60000) } }, transaction });
  if (occupied) fail(409, 'Driver already has a trip at that time');
  return { driver, vehicle };
}

async function assign(m, offer, vehicle, transaction) {
  const q = m.itinerary;
  if (!open(m)) fail(409, 'Request closed');
  // A private execution trip gives pickup, chat and tracking their normal booking context.
  const trip = await Trip.create({
    passengerRequestId: m.id, driverId: offer.driverId, vehicleId: vehicle.id,
    origin: q.origin.name, destination: q.destination.name,
    originLatitude: q.origin.latitude, originLongitude: q.origin.longitude,
    destinationLatitude: q.destination.latitude, destinationLongitude: q.destination.longitude,
    departureAt: m.requestedDeparture, seats: q.seats, contributionDh: offer.price,
    routeDistanceKm: q.distanceKm, vehicleCategory: vehicle.vehicleType,
    confirmedPassengerCount: q.seats, totalOccupants: q.seats + 1, pricingFinalizedAt: new Date(),
  }, { transaction });
  const booking = await Booking.create({
    tripId: trip.id, passengerId: m.passengerId, requestGroup: m.id, status: 'CONFIRMED',
    seatsBooked: q.seats, offeredPrice: q.price, driverPrice: offer.price, acceptedPrice: offer.price,
    pickupLatitude: q.origin.latitude, pickupLongitude: q.origin.longitude, pickupAddress: q.origin.name,
    destinationLatitude: q.destination.latitude, destinationLongitude: q.destination.longitude,
    destinationAddress: q.destination.name,
  }, { transaction });
  await offer.update({ status: 'ACCEPTED' }, { transaction });
  await rejectOthers(m, transaction);
  await m.update({ status: 'ACCEPTED', bookingId: booking.id }, { transaction });
  afterCommit(transaction, () => Promise.all([
    notify(m.passengerId, 'request_booked', m.id, 'Ride confirmed', 'View your driver in My Requests.'),
    notify(offer.driverId, 'request_booked', m.id, 'Ride confirmed', 'View the booking in My Trips.'),
  ]));
  return { ...overview(m), tripId: trip.id };
}

async function rejectOthers(m, transaction) {
  await Offer.update({ status: 'REJECTED' }, { where: { requestId: m.id, status: 'PENDING' }, transaction });
  afterCommit(transaction, () => require('../../modules/notifications/notification.socket').invalidateDiscovery());
}

async function decide(uid, id, action, input) {
  return repo.transaction(async transaction => {
    const m = await Match.findByPk(id, { transaction, lock: transaction.LOCK.UPDATE });
    if (!m?.requestedDeparture) fail(404, 'Request not found');
    const responding = action === 'accept' || action === 'offer';
    const user = await actor(uid, responding, transaction);
    if (responding ? user.id === m.passengerId : user.id !== m.passengerId) fail(403, 'Not authorized');
    if (!open(m)) fail(409, 'Request closed');
    if (action === 'cancel') {
      await m.update({ status: 'CANCELLED' }, { transaction });
      await rejectOthers(m, transaction);
      return overview(m);
    }
    if (responding) {
      if (!await User.findOne({ where: { id: m.passengerId, ...verified }, transaction })) {
        fail(409, 'Passenger unavailable');
      }
      const { vehicle } = await validateDriver(m, user.id, input.vehicleId, transaction);
      const existing = await Offer.findOne({ where: { requestId: id, driverId: user.id }, transaction });
      if (action === 'offer' && (existing || input.price === m.itinerary.price)) {
        fail(409, 'Already replied or price unchanged');
      }
      const values = { requestId: id, driverId: user.id, vehicleId: vehicle.id,
        price: action === 'accept' ? m.itinerary.price : input.price };
      const offer = existing ? await existing.update(values, { transaction })
        : await Offer.create(values, { transaction });
      if (action === 'accept') return assign(m, offer, vehicle, transaction);
      afterCommit(transaction, () => notify(m.passengerId, 'request_offer', id,
        'New counteroffer', 'Compare driver offers in My Requests.', offer.id));
      return { id: offer.id, status: offer.status };
    }
    const offer = await Offer.findOne({ where: { id: input.offerId, requestId: id, status: 'PENDING' },
      transaction, lock: transaction.LOCK.UPDATE });
    if (!offer) fail(409, 'Offer unavailable');
    if (action === 'reject') {
      await offer.update({ status: 'REJECTED' }, { transaction });
      afterCommit(transaction, () => notify(offer.driverId, 'request_rejected', id,
        'Offer declined', 'The passenger declined your offer.', offer.id));
      return { status: 'REJECTED' };
    }
    const { driver, vehicle } = await validateDriver(m, offer.driverId, offer.vehicleId, transaction);
    if (action === 'preview') return offerDetails(m, offer, driver, vehicle);
    if (action !== 'confirm' || Number(offer.price) !== input.price) fail(409, 'Offer changed');
    return assign(m, offer, vehicle, transaction);
  });
}

async function passengerPhoto(uid, id) {
  const data = await get(uid, id, true);
  return { photo: await photo(data.passenger.id) };
}

module.exports = { submit, list, refresh, get, decide, passengerPhoto };
