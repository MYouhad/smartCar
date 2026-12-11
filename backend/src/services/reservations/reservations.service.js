const reservationsRepository = require('../../repositories/reservations/reservations.repository');
const { remainingSeats, confirmedSeatCount, findConfirmedBookings } = require('../../repositories/trips/trip-capacity');

function reservationError(statusCode, publicMessage) {
  return Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

async function availableSeats(trip, transaction) {
  const bookings = await findConfirmedBookings([trip.id], transaction);
  return remainingSeats(trip.seats, confirmedSeatCount(bookings));
}

async function create(firebaseUid, { tripId, seatsBooked }) {
  return reservationsRepository.transaction(async (transaction) => {
    const passengerId = await reservationsRepository.resolveVerifiedUserId(firebaseUid, transaction);
    const trip = await reservationsRepository.findTripForUpdate(tripId, transaction);
    if (!trip) {
      throw reservationError(404, 'Trip not found');
    }

    if (trip.driverId === passengerId) {
      throw reservationError(403, 'Drivers cannot reserve a seat on their own trip');
    }

    if (trip.status !== 'published' || Date.parse(trip.departureAt) <= Date.now()) {
      throw reservationError(409, 'Trip is not open for reservations');
    }

    const existing = await reservationsRepository.findActiveBookingForPassenger(
      tripId,
      passengerId,
      transaction,
    );
    if (existing) {
      throw reservationError(409, 'You already have an active reservation for this trip');
    }

    if (await availableSeats(trip, transaction) < seatsBooked) {
      throw reservationError(409, 'Not enough available seats');
    }

    return reservationsRepository.createBooking(
      { tripId, passengerId, seatsBooked },
      transaction,
    );
  });
}

async function listMine(firebaseUid, scope) {
  return reservationsRepository.listForPassenger(firebaseUid, scope);
}

async function getById(firebaseUid, reservationId) {
  const reservation = await reservationsRepository.findByIdForParticipant(
    firebaseUid,
    reservationId,
  );
  if (!reservation) {
    throw reservationError(404, 'Reservation not found');
  }
  return reservation;
}

async function listDriverRequests(firebaseUid, filters) {
  return reservationsRepository.listForDriver(firebaseUid, filters);
}

async function accept(firebaseUid, reservationId) {
  return reservationsRepository.transaction(async (transaction) => {
    const driverId = await reservationsRepository.resolveUserId(firebaseUid, transaction);
    const { trip, booking } = await reservationsRepository.findTripAndBookingForUpdate(reservationId, transaction);
    if (!booking || trip.driverId !== driverId) {
      throw reservationError(404, 'Reservation not found');
    }

    if (booking.status !== 'PENDING') {
      throw reservationError(409, 'Only pending reservations can be accepted');
    }

    if (trip.status !== 'published' || Date.parse(trip.departureAt) <= Date.now()) {
      throw reservationError(409, 'Trip is no longer open for accepting reservations');
    }

    if (await availableSeats(trip, transaction) < Number(booking.seatsBooked)) {
      throw reservationError(409, 'Not enough available seats to accept this reservation');
    }

    return reservationsRepository.updateBookingStatus(booking, 'CONFIRMED', transaction);
  });
}

async function reject(firebaseUid, reservationId, reason = '') {
  if (typeof reason !== 'string') {
    throw reservationError(400, 'Reason must be a string');
  }
  return reservationsRepository.transaction(async (transaction) => {
    const driverId = await reservationsRepository.resolveUserId(firebaseUid, transaction);
    const { trip, booking } = await reservationsRepository.findTripAndBookingForUpdate(reservationId, transaction);
    if (!booking || trip.driverId !== driverId) {
      throw reservationError(404, 'Reservation not found');
    }

    if (booking.status !== 'PENDING') {
      throw reservationError(409, 'Only pending reservations can be rejected');
    }

    const trimmedReason = reason.trim();
    return reservationsRepository.updateBookingStatus(
      booking,
      'REJECTED',
      transaction,
      trimmedReason ? { rejectionReason: trimmedReason } : undefined,
    );
  });
}

async function cancel(firebaseUid, reservationId) {
  return reservationsRepository.transaction(async (transaction) => {
    const passengerId = await reservationsRepository.resolveUserId(firebaseUid, transaction);
    const { trip, booking } = await reservationsRepository.findTripAndBookingForUpdate(reservationId, transaction);
    if (!booking || booking.passengerId !== passengerId) {
      throw reservationError(404, 'Reservation not found');
    }

    if (!['PENDING', 'CONFIRMED'].includes(booking.status)) {
      throw reservationError(409, 'Only pending or confirmed reservations can be cancelled');
    }

    if (trip.status !== 'published') {
      throw reservationError(409, 'Cannot cancel a reservation after the trip has started, completed, or been cancelled');
    }

    return reservationsRepository.updateBookingStatus(booking, 'CANCELLED', transaction);
  });
}

module.exports = {
  create,
  listMine,
  get: getById,
  getById,
  listIncoming: listDriverRequests,
  listDriverRequests,
  accept,
  reject,
  cancel,
};
