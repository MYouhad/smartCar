const { Op, Transaction } = require('sequelize');
const sequelize = require('../../config/database');
const Booking = require('../../models/booking');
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
    seatsBooked: Number(booking.seatsBooked),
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
      departureAt: trip.departureAt instanceof Date ? trip.departureAt.toISOString() : trip.departureAt,
      availableSeats: remainingSeats(trip.seats, confirmedSeats),
      contributionDh: trip.contributionDh === null || trip.contributionDh === undefined
        ? null
        : Number(trip.contributionDh),
      status: trip.status,
      driver: driver ? {
        id: driver.id,
        fullName: driver.fullName,
        university: driver.university,
        universityVerified: Boolean(driver.universityVerified),
      } : undefined,
      vehicle: vehicle ? {
        id: vehicle.id,
        make: vehicle.make,
        model: vehicle.model,
        color: vehicle.color,
        year: vehicle.year,
        passengerCapacity: Number(vehicle.passengerCapacity),
      } : undefined,
    } : undefined,
  };
}

async function serializeReservations(bookings, transactionHandle, reviewedTripIds = new Set()) {
  const tripIds = [...new Set(bookings.map((booking) => booking.tripId))];
  const confirmed = tripIds.length ? await findConfirmedBookings(tripIds, transactionHandle) : [];
  return bookings.map((booking) => serializeReservation(booking, {
    reviewedTripIds,
    confirmedSeats: confirmedSeatCount(confirmed.filter((row) => row.tripId === booking.tripId)),
  }));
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
    attributes: ['tripId'],
    transaction: transactionHandle,
  });
  if (!candidate) return {};
  const trip = await findTripForUpdate(candidate.tripId, transactionHandle);
  if (!trip) return {};
  const booking = await Booking.findByPk(bookingId, {
    transaction: transactionHandle,
    lock: transactionHandle.LOCK.UPDATE,
  });
  return { trip, booking };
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
          { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity'] },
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
  return reservation;
}

async function createBooking({ tripId, passengerId, seatsBooked }, transactionHandle) {
  const created = await Booking.create({
    tripId,
    passengerId,
    seatsBooked,
    status: 'PENDING',
  }, { transaction: transactionHandle });

  const full = await Booking.findByPk(created.id, {
    transaction: transactionHandle,
    include: [
      {
        model: Trip,
        as: 'trip',
        include: [
          { model: User, as: 'driver', attributes: ['id', 'fullName', 'university', 'universityVerified'] },
          { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity'] },
        ],
      },
    ],
  });
  const [reservation] = await serializeReservations([full], transactionHandle);
  return reservation;
}

async function updateBookingStatus(booking, status, transactionHandle, extraFields) {
  await booking.update({ status, ...extraFields }, { transaction: transactionHandle });
  const full = await Booking.findByPk(booking.id, {
    transaction: transactionHandle,
    include: [
      {
        model: Trip,
        as: 'trip',
        include: [
          { model: User, as: 'driver', attributes: ['id', 'fullName', 'university', 'universityVerified'] },
          { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity'] },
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
          { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity'] },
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
    return serialized.filter((r) => ['PENDING', 'CONFIRMED'].includes(r.status) && ['published', 'in_progress'].includes(r.trip?.status));
  }
  if (scope === 'history') {
    return serialized.filter((r) => ['CANCELLED', 'REJECTED', 'COMPLETED'].includes(r.status) || ['completed', 'cancelled'].includes(r.trip?.status));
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
          { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity'] },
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

module.exports = {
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
