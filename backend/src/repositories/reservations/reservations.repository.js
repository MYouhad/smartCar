const { Op, Transaction } = require('sequelize');
const sequelize = require('../../config/database');
const Booking = require('../../models/booking');
const TripPricingAdjustment = require('../../models/trip-pricing-adjustment');
const Trip = require('../../models/trip');
const Vehicle = require('../../models/vehicle');
const Review = require('../../models/review');
const { User } = require('../../services/authentication/authentication.service');
const { findOwnerId, requireOwnerId } = require('../driver-owner');
const { remainingSeats, confirmedSeatCount, findConfirmedBookings } = require('../trips/trip-capacity');

function serializeReservation(booking, { reviewedTripIds = new Set(), confirmedSeats = 0 } = {}) {
  const trip = booking.trip || null;
  const driver = trip?.driver || null;
  const vehicle = trip?.vehicle || null;
  const passenger = booking.passenger || null;
  const hasReviewed = trip ? reviewedTripIds.has(trip.id) : false;
  const isCompletedTrip = trip?.status === 'completed';
  const effectiveStatus = (booking.status === 'CONFIRMED' && isCompletedTrip)
    ? 'COMPLETED'
    : booking.status;

  return {
    id: booking.id,
    tripId: booking.tripId,
    passengerId: booking.passengerId,
    offered_price: booking.offeredPrice == null ? null : Number(booking.offeredPrice),
    driver_price: booking.driverPrice == null ? null : Number(booking.driverPrice),
    accepted_price: booking.acceptedPrice == null ? null : Number(booking.acceptedPrice),
    requestGroup: booking.requestGroup,
    arrivedAt: booking.arrivedAt,
    startedAt: booking.startedAt,
    completedAt: booking.completedAt,
    expired: booking.status === 'PENDING' && (trip?.status !== 'published' ||
      Date.parse(trip.departureAt) <= Date.now() || remainingSeats(trip.seats, confirmedSeats) < booking.seatsBooked),
    seatsBooked: Number(booking.seatsBooked),
    pickup_latitude: booking.pickupLatitude ?? null,
    pickup_longitude: booking.pickupLongitude ?? null,
    pickup_address: booking.pickupAddress ?? null,
    destination_latitude: booking.destinationLatitude ?? null,
    destination_longitude: booking.destinationLongitude ?? null,
    destination_address: booking.destinationAddress ?? null,
    status: effectiveStatus,
    rawStatus: booking.status,
    createdAt: booking.createdAt instanceof Date ? booking.createdAt.toISOString() : booking.createdAt,
    updatedAt: booking.updatedAt instanceof Date ? booking.updatedAt.toISOString() : booking.updatedAt,
    paymentMethod: 'CASH',
    paymentTiming: 'DIRECT_BETWEEN_DRIVER_AND_PASSENGER',
    paymentInfo: {
      method: 'CASH',
      timing: 'DIRECT_BETWEEN_DRIVER_AND_PASSENGER',
      note: 'Payment is made directly to the driver in cash. SmartCar does not process this payment.',
    },
    canCancel: ['PENDING', 'CONFIRMED'].includes(booking.status) && trip?.status === 'published',
    hasReviewed,
    canReview: ['CONFIRMED', 'COMPLETED'].includes(effectiveStatus) && isCompletedTrip && !hasReviewed,
    passenger: passenger ? {
      id: passenger.id,
      fullName: passenger.fullName,
      university: passenger.university,
      universityVerified: Boolean(passenger.universityVerified),
    } : undefined,
    trip: trip ? {
      id: trip.id,
      driverId: trip.driverId,
      origin: trip.origin,
      destination: trip.destination,
      originLatitude: trip.originLatitude ?? null,
      originLongitude: trip.originLongitude ?? null,
      destinationLatitude: trip.destinationLatitude ?? null,
      destinationLongitude: trip.destinationLongitude ?? null,
      departureAt: trip.departureAt instanceof Date ? trip.departureAt.toISOString() : trip.departureAt,
      availableSeats: remainingSeats(trip.seats, confirmedSeats),
      contributionDh: trip.contributionDh === null || trip.contributionDh === undefined
        ? null
        : Number(trip.contributionDh),
      routeDistanceKm: trip.routeDistanceKm == null ? null : Number(trip.routeDistanceKm),
      vehicleCategory: trip.vehicleCategory ?? null,
      fuelType: trip.fuelType ?? null,
      fuelPriceDh: trip.fuelPriceDh == null ? null : Number(trip.fuelPriceDh),
      fuelConsumptionLPer100Km: trip.fuelConsumptionLPer100Km == null
        ? null : Number(trip.fuelConsumptionLPer100Km),
      estimatedTotalCostDh: trip.estimatedTotalCostDh == null
        ? null : Number(trip.estimatedTotalCostDh),
      confirmedPassengerCount: Number(trip.confirmedPassengerCount || 0),
      totalOccupants: Number(trip.totalOccupants || 1),
      pricingFinalizedAt: trip.pricingFinalizedAt ?? null,
      status: trip.status,
      driver: driver ? {
        id: driver.id,
        fullName: driver.fullName,
        university: driver.university,
        universityVerified: Boolean(driver.universityVerified),
      } : undefined,
      vehicle: vehicle ? {
        id: vehicle.id,
        registrationNumber: ['CONFIRMED', 'COMPLETED'].includes(effectiveStatus)
          ? vehicle.registrationNumber : undefined,
        make: vehicle.make,
        model: vehicle.model,
        color: vehicle.color,
        year: vehicle.year,
        passengerCapacity: Number(vehicle.passengerCapacity),
        vehicleType: vehicle.vehicleType ?? null,
        fuelType: vehicle.fuelType ?? null,
      } : undefined,
    } : undefined,
  };
}

async function serializeReservations(bookings, transactionHandle, reviewedTripIds = new Set()) {
  const tripIds = [...new Set(bookings.map((booking) => booking.tripId))];
  const [confirmed, history] = await Promise.all([
    tripIds.length ? findConfirmedBookings(tripIds, transactionHandle) : [],
    tripIds.length ? TripPricingAdjustment.findAll({
      where: { tripId: tripIds }, order: [['createdAt', 'ASC']], transaction: transactionHandle,
    }) : [],
  ]);
  const historyByTrip = new Map();
  for (const row of history) {
    const items = historyByTrip.get(row.tripId) || [];
    items.push({
      id: row.id,
      reason: row.reason,
      previousContributionDh: row.previousContributionDh == null
        ? null : Number(row.previousContributionDh),
      contributionDh: Number(row.contributionDh),
      confirmedPassengerCount: Number(row.confirmedPassengerCount),
      totalOccupants: Number(row.totalOccupants),
      estimatedTotalCostDh: Number(row.estimatedTotalCostDh),
      createdAt: row.createdAt instanceof Date ? row.createdAt.toISOString() : row.createdAt,
    });
    historyByTrip.set(row.tripId, items);
  }
  return bookings.map((booking) => {
    const result = serializeReservation(booking, {
    reviewedTripIds,
    confirmedSeats: confirmedSeatCount(confirmed.filter((row) => row.tripId === booking.tripId)),
    });
    if (result.trip) result.trip.pricingHistory = historyByTrip.get(booking.tripId) || [];
    return result;
  });
}

function transaction(operation) {
  return sequelize.transaction({ isolationLevel: Transaction.ISOLATION_LEVELS.READ_COMMITTED }, operation);
}

async function resolveUserId(firebaseUid, transactionHandle) {
  return requireOwnerId(firebaseUid, transactionHandle);
}

async function resolveVerifiedUserId(firebaseUid, transactionHandle) {
  const user = await User.findOne({
    where: { firebaseUid },
    attributes: ['id', 'firebaseUid', 'universityVerified', 'status'],
    transaction: transactionHandle,
  });
  if (!user || user.firebaseUid !== firebaseUid) {
    const message = 'SmartCar user profile not found';
    throw Object.assign(new Error(message), { statusCode: 404, publicMessage: message });
  }
  if (user.status === 'SUSPENDED') {
    const message = 'Suspended accounts cannot create reservations';
    throw Object.assign(new Error(message), { statusCode: 403, publicMessage: message });
  }
  if (user.universityVerified !== true) {
    const message = 'Verified university membership required';
    throw Object.assign(new Error(message), { statusCode: 403, publicMessage: message });
  }
  return user.id;
}

async function findOptionalUserId(firebaseUid, transactionHandle) {
  return findOwnerId(firebaseUid, transactionHandle);
}

async function findTripForUpdate(tripId, transactionHandle) {
  return Trip.findByPk(tripId, {
    transaction: transactionHandle,
    lock: transactionHandle?.LOCK.UPDATE,
  });
}

async function findTripAndBookingForUpdate(bookingId, transactionHandle) {
  // The trip ID is immutable. Discover it without taking a booking lock.
  const candidate = await Booking.findByPk(bookingId, {
    attributes: ['tripId', 'requestGroup'],
    transaction: transactionHandle,
  });
  if (!candidate) return {};
  // Serialize competing confirmations and cancellation before locking individual trips.
  const match = candidate.requestGroup ? await require('../../models/ride-match')
    .findByPk(candidate.requestGroup, { transaction: transactionHandle, lock: transactionHandle.LOCK.UPDATE }) : null;
  const trip = await findTripForUpdate(candidate.tripId, transactionHandle);
  if (!trip) return {};
  const booking = await Booking.findByPk(bookingId, {
    transaction: transactionHandle,
    lock: transactionHandle.LOCK.UPDATE,
  });
  return { trip, booking, match };
}

async function findActiveBookingForPassenger(tripId, passengerId, transactionHandle) {
  return Booking.findOne({
    where: {
      tripId,
      passengerId,
      status: { [Op.in]: ['PENDING', 'CONFIRMED'] },
    },
    transaction: transactionHandle,
    lock: transactionHandle?.LOCK.UPDATE,
  });
}

async function findByIdForParticipant(firebaseUid, reservationId) {
  const userId = await findOptionalUserId(firebaseUid);
  if (!userId) return null;

  const booking = await Booking.findByPk(reservationId, {
    include: [
      {
        model: Trip,
        as: 'trip',
        include: [
          { model: User, as: 'driver', attributes: ['id', 'fullName', 'university', 'universityVerified'] },
          { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'registrationNumber', 'year', 'passengerCapacity', 'vehicleType', 'fuelType'] },
        ],
      },
      {
        model: User,
        as: 'passenger',
        attributes: ['id', 'fullName', 'university', 'universityVerified'],
      },
    ],
  });

  if (!booking) return null;
  const isParticipant = booking.passengerId === userId || booking.trip?.driverId === userId;
  if (!isParticipant) return null;

  const reviewed = await Review.findOne({
    where: { tripId: booking.tripId, reviewerId: userId },
    attributes: ['tripId'],
    raw: true,
  });
  const [reservation] = await serializeReservations(
    [booking],
    undefined,
    reviewed ? new Set([reviewed.tripId]) : new Set(),
  );
  if (booking.passengerId === userId && booking.trip) {
    const driverId = booking.trip.driverId;
    const reviews = await Review.findAll({ where: { revieweeId: driverId }, attributes: ['rating'] });
    reservation.rating = reviews.length
      ? (reviews.reduce((sum, row) => sum + row.rating, 0) / reviews.length).toFixed(1) : null;
    reservation.trips = await Trip.count({ where: { driverId, status: 'completed' } });
    if (booking.status === 'CONFIRMED' && ['published', 'in_progress'].includes(booking.trip.status)) {
      reservation.location = await require('../live-trip-location.repository').latest(booking.tripId);
      const moving = booking.trip.status === 'in_progress';
      reservation.route = await require('../../services/reservations/route-estimate')(
        reservation.location, moving
          ? { latitude: booking.destinationLatitude, longitude: booking.destinationLongitude }
          : { latitude: booking.pickupLatitude, longitude: booking.pickupLongitude });

    }
  }
  return reservation;
}

async function createBooking({
  tripId,
  passengerId,
  seatsBooked,
  offeredPrice, acceptedPrice, requestGroup,
  pickupLatitude = null,
  pickupLongitude = null,
  pickupAddress = null,
  destinationLatitude = null,
  destinationLongitude = null,
  destinationAddress = null,
}, transactionHandle, status = 'PENDING') {
  const created = await Booking.create({
    tripId,
    passengerId,
    seatsBooked,
    offeredPrice, acceptedPrice, requestGroup,
    pickupLatitude,
    pickupLongitude,
    pickupAddress,
    destinationLatitude,
    destinationLongitude,
    destinationAddress,
    status,
  }, { transaction: transactionHandle });

  const full = await Booking.findByPk(created.id, {
    transaction: transactionHandle,
    include: [
      {
        model: Trip,
        as: 'trip',
        include: [
          { model: User, as: 'driver', attributes: ['id', 'fullName', 'university', 'universityVerified'] },
          { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'registrationNumber', 'year', 'passengerCapacity', 'vehicleType', 'fuelType'] },
        ],
      },
    ],
  });
  const [reservation] = await serializeReservations([full], transactionHandle);
  return reservation;
}

async function updateBookingStatus(booking, status, transactionHandle, extraFields, afterUpdate) {
  await booking.update({ status, ...extraFields }, { transaction: transactionHandle });
  if (afterUpdate) await afterUpdate();
  const full = await Booking.findByPk(booking.id, {
    transaction: transactionHandle,
    include: [
      {
        model: Trip,
        as: 'trip',
        include: [
          { model: User, as: 'driver', attributes: ['id', 'fullName', 'university', 'universityVerified'] },
          { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'registrationNumber', 'year', 'passengerCapacity', 'vehicleType', 'fuelType'] },
        ],
      },
      {
        model: User,
        as: 'passenger',
        attributes: ['id', 'fullName', 'university', 'universityVerified'],
      },
    ],
  });
  const [reservation] = await serializeReservations([full], transactionHandle);
  return reservation;
}

async function listForPassenger(firebaseUid, scope = 'all') {
  const passengerId = await findOptionalUserId(firebaseUid);
  if (!passengerId) return [];

  const bookings = await Booking.findAll({
    where: { passengerId },
    include: [
      {
        model: Trip,
        as: 'trip',
        include: [
          { model: User, as: 'driver', attributes: ['id', 'fullName', 'university', 'universityVerified'] },
          { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'registrationNumber', 'year', 'passengerCapacity', 'vehicleType', 'fuelType'] },
        ],
      },
    ],
    order: [['createdAt', 'DESC']],
  });

  const reviews = await Review.findAll({
    where: { reviewerId: passengerId },
    attributes: ['tripId'],
    raw: true,
  });
  const reviewedTripIds = new Set(reviews.map((r) => r.tripId));

  const serialized = await serializeReservations(bookings, undefined, reviewedTripIds);
  if (scope === 'upcoming') {
    return serialized.filter((r) => !r.expired && ['PENDING', 'CONFIRMED'].includes(r.status) && ['published', 'in_progress'].includes(r.trip?.status));
  }
  if (scope === 'history') {
    return serialized.filter((r) => r.expired || ['CANCELLED', 'REJECTED', 'COMPLETED'].includes(r.status) || ['completed', 'cancelled'].includes(r.trip?.status));
  }
  return serialized;
}

async function listForDriver(firebaseUid, { status, tripId } = {}) {
  const driverId = await findOptionalUserId(firebaseUid);
  if (!driverId) return [];

  const bookingWhere = {};
  if (status === 'COMPLETED') {
    bookingWhere.status = { [Op.in]: ['CONFIRMED', 'COMPLETED'] };
  } else if (status) {
    bookingWhere.status = status;
  }
  if (tripId) bookingWhere.tripId = tripId;

  const bookings = await Booking.findAll({
    where: bookingWhere,
    include: [
      {
        model: Trip,
        as: 'trip',
        where: { driverId },
        include: [
          { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'registrationNumber', 'year', 'passengerCapacity', 'vehicleType', 'fuelType'] },
        ],
      },
      {
        model: User,
        as: 'passenger',
        attributes: ['id', 'fullName', 'university', 'universityVerified'],
      },
    ],
    order: [['createdAt', 'DESC']],
  });

  const serialized = await serializeReservations(bookings);
  if (status) {
    return serialized.filter((reservation) => reservation.status === status);
  }
  return serialized;
}

async function closeAlternatives(booking, transaction) {
  if (!booking.requestGroup) return;
  await Booking.update({ status: 'CANCELLED' }, {
    where: { passengerId: booking.passengerId, requestGroup: booking.requestGroup,
      status: 'PENDING', id: { [Op.ne]: booking.id } }, transaction,
  });
}

async function pendingGroup(booking, transaction) {
  if (!booking.requestGroup) return [booking];
  return Booking.findAll({
    where: { requestGroup: booking.requestGroup, passengerId: booking.passengerId, status: 'PENDING' },
    order: [['id', 'ASC']], transaction, lock: transaction.LOCK.UPDATE,
  });
}

module.exports = {
  pendingGroup,
  closeAlternatives,
  transaction,
  resolveUserId,
  resolveVerifiedUserId,
  findTripForUpdate,
  findTripAndBookingForUpdate,
  findActiveBookingForPassenger,
  findByIdForParticipant,
  createBooking,
  updateBookingStatus,
  listForPassenger,
  listForDriver,
};
