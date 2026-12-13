const reservationsRepository = require('../../repositories/reservations/reservations.repository');
const { remainingSeats, confirmedSeatCount, findConfirmedBookings } = require('../../repositories/trips/trip-capacity');

const notifyAfterCommit = require('./ride-notifications');
const tripPricing = require('../trips/trip-pricing.service');

function reservationError(statusCode, publicMessage) {
  return Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

async function availableSeats(trip, transaction) {
  const bookings = await findConfirmedBookings([trip.id], transaction);
  return remainingSeats(trip.seats, confirmedSeatCount(bookings));
}

async function create(firebaseUid, payload) {
  const {
    tripId,
    seatsBooked,
    pickup_latitude: pickupLatSnake,
    pickup_longitude: pickupLonSnake,
    pickup_address: pickupAddrSnake,
    pickupLatitude: pickupLatCamel,
    pickupLongitude: pickupLonCamel,
    pickupAddress: pickupAddrCamel,
    destination_latitude: destLatSnake,
    destination_longitude: destLonSnake,
    destination_address: destAddrSnake,
    destinationLatitude: destLatCamel,
    destinationLongitude: destLonCamel,
    destinationAddress: destAddrCamel,
  } = payload;
  const pickupLatitude = pickupLatSnake ?? pickupLatCamel ?? null;
  const pickupLongitude = pickupLonSnake ?? pickupLonCamel ?? null;
  const rawAddress = pickupAddrSnake ?? pickupAddrCamel;
  const pickupAddress = typeof rawAddress === 'string' && rawAddress.trim().length > 0
    ? rawAddress.trim()
    : null;
  const destinationLatitude = destLatSnake ?? destLatCamel ?? null;
  const destinationLongitude = destLonSnake ?? destLonCamel ?? null;
  const rawDestAddress = destAddrSnake ?? destAddrCamel;
  const destinationAddress = typeof rawDestAddress === 'string' && rawDestAddress.trim().length > 0
    ? rawDestAddress.trim()
    : null;

  return reservationsRepository.transaction(async (transaction) => {
    const passengerId = await reservationsRepository.resolveVerifiedUserId(firebaseUid, transaction);
    const requestGroup = require('node:crypto').randomUUID();
    const trips = [];
    for (const id of [...new Set([tripId, ...(payload.alternatives || [])])].sort()) {
      trips.push(await reservationsRepository.findTripForUpdate(id, transaction));
    }
    const primary = trips.find(t => t?.id === tripId);
    if (!primary) throw reservationError(404, "Trip not found");
    let result;
    for (const trip of trips) {
      if (trip && (trip.origin !== primary.origin || trip.destination !== primary.destination ||
          Math.abs(Date.parse(trip.departureAt) - Date.parse(primary.departureAt)) > 3600000)) {
        throw reservationError(400, 'Choose trips on the same route within one hour');
      }
      if (!trip) {
        throw reservationError(404, 'Trip not found');
      }

      if (trip.passengerRequestId) throw reservationError(409, 'Private ride');
      if (trip.driverId === passengerId) {
        throw reservationError(403, 'Drivers cannot reserve a seat on their own trip');
      }

      if (trip.status !== 'published' || Date.parse(trip.departureAt) <= Date.now()) {
        throw reservationError(409, 'Trip is not open for reservations');
      }

      const existing = await reservationsRepository.findActiveBookingForPassenger(
        trip.id,
        passengerId,
        transaction,
      );
      if (existing) {
        throw reservationError(409, 'You already have an active reservation for this trip');
      }

      if (await availableSeats(trip, transaction) < seatsBooked) {
        throw reservationError(409, 'Not enough available seats');
      }

      const created = await reservationsRepository.createBooking(
        {
          tripId: trip.id,
          requestGroup,
          passengerId,
          seatsBooked,
          pickupLatitude,
          pickupLongitude,
          pickupAddress,
          destinationLatitude,
          destinationLongitude,
          destinationAddress,
        },
        transaction,
      );
      if (trip.id === tripId) result = created;
      notifyAfterCommit(transaction, trip.driverId, created.id, 'request');
    }
    return result;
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

async function respond(firebaseUid, reservationId, price, confirming = false, location) {
  return reservationsRepository.transaction(async (transaction) => {
    const driverId = await reservationsRepository.resolveUserId(firebaseUid, transaction);
    const { trip, booking, match } = await reservationsRepository.findTripAndBookingForUpdate(reservationId, transaction);
    if (!booking || (confirming ? booking.passengerId : trip.driverId) !== driverId) {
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

    if (match) {
      if (confirming) await reservationsRepository.resolveVerifiedUserId(firebaseUid, transaction);
      await require('./matching').validateReply(match, trip, booking, transaction);
    }
    if (booking.offeredPrice != null) {
      if (!confirming) {
        if (booking.driverPrice != null) throw reservationError(409, 'Already responded');
        if (match) await match.update({ status: 'offers_received' }, { transaction });
        notifyAfterCommit(transaction, booking.passengerId, booking.id, 'quote');
        return reservationsRepository.updateBookingStatus(booking, 'PENDING', transaction,
          { driverPrice: price ?? booking.offeredPrice,
            ...(match && location ? { offerLocation: { ...location, at: Date.now() } } : {}) });
      }
      if (!price || price !== Number(booking.driverPrice)) throw reservationError(409, 'Offer unavailable');
      if (match) await match.update({ status: 'accepted', bookingId: booking.id }, { transaction });
      await reservationsRepository.closeAlternatives(booking, transaction);
      notifyAfterCommit(transaction, trip.driverId, booking.id, 'confirmed');
      return reservationsRepository.updateBookingStatus(booking, 'CONFIRMED', transaction,
        { acceptedPrice: booking.driverPrice },
        () => tripPricing.adjustForConfirmedBookings(trip, transaction, 'PASSENGER_JOINED'));
    }
    if (confirming || price) throw reservationError(409, 'No negotiated offer');
    notifyAfterCommit(transaction, booking.passengerId, booking.id, 'confirmed');
    return reservationsRepository.updateBookingStatus(
      booking,
      'CONFIRMED',
      transaction,
      undefined,
      () => tripPricing.adjustForConfirmedBookings(trip, transaction, 'PASSENGER_JOINED'),
    );
  });
}

function accept(uid, id) { return respond(uid, id); }

async function reject(firebaseUid, reservationId, reason = '') {
  if (typeof reason !== 'string') {
    throw reservationError(400, 'Reason must be a string');
  }
  return reservationsRepository.transaction(async (transaction) => {
    const driverId = await reservationsRepository.resolveUserId(firebaseUid, transaction);
    const { trip, booking, match } = await reservationsRepository.findTripAndBookingForUpdate(reservationId, transaction);
    if (!booking || trip.driverId !== driverId) {
      throw reservationError(404, 'Reservation not found');
    }

    if (booking.status !== 'PENDING') {
      throw reservationError(409, 'Only pending reservations can be rejected');
    }

    if (match && match.status === 'accepted') throw reservationError(409, 'Already confirmed');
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
    const { trip, booking, match } = await reservationsRepository.findTripAndBookingForUpdate(reservationId, transaction);
    if (!booking || booking.passengerId !== passengerId) {
      throw reservationError(404, 'Reservation not found');
    }

    if (!['PENDING', 'CONFIRMED'].includes(booking.status)) {
      throw reservationError(409, 'Only pending or confirmed reservations can be cancelled');
    }

    if (trip.status !== 'published') {
      throw reservationError(409, 'Cannot cancel a reservation after the trip has started, completed, or been cancelled');
    }

    const wasConfirmed = booking.status === 'CONFIRMED';
    if (!wasConfirmed && match) await match.update({ status: 'cancelled' }, { transaction });
    if (!wasConfirmed) await reservationsRepository.closeAlternatives(booking, transaction);
    return reservationsRepository.updateBookingStatus(
      booking,
      'CANCELLED',
      transaction,
      undefined,
      wasConfirmed
        ? () => tripPricing.adjustForConfirmedBookings(trip, transaction, 'PASSENGER_CANCELLED')
        : undefined,
    );
  });
}

async function reviseFare(uid, id, price, previous) {
  return reservationsRepository.transaction(async transaction => {
    const passengerId = await reservationsRepository.resolveUserId(uid, transaction);
    const { booking, trip, match } = await reservationsRepository.findTripAndBookingForUpdate(id, transaction);
    if (match) throw reservationError(409, 'Cancel and resubmit to change the fare');
    if (!booking || booking.passengerId !== passengerId) {
      throw reservationError(404, 'Reservation not found');
    }
    if (booking.status !== 'PENDING' || booking.offeredPrice == null ||
        trip.status !== 'published' || Date.parse(trip.departureAt) <= Date.now() ||
        await availableSeats(trip, transaction) < booking.seatsBooked) {
      throw reservationError(409, 'This request is no longer available');
    }
    const group = await reservationsRepository.pendingGroup(booking, transaction);
    if (!group.length || group.some(row => row.driverPrice != null || Number(row.offeredPrice) !== previous)) {
      throw reservationError(409, 'Offer changed or a driver has already replied');
    }
    for (const row of group) {
      await row.update({ offeredPrice: price }, { transaction });
    }
    return { offered_price: price };
  });
}

module.exports = {
  reviseFare,
  create,
  listMine,
  get: getById,
  getById,
  listIncoming: listDriverRequests,
  listDriverRequests,
  accept,
  respond,
  reject,
  cancel,
};
