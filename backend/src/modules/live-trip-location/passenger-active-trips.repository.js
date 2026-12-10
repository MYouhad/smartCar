const Booking = require('../../models/booking');
const Trip = require('../../models/trip');
const { findOwnerId } = require('../../repositories/driver-owner');

async function listActiveBookings(firebaseUid) {
  const passengerId = await findOwnerId(firebaseUid);
  if (!passengerId) return null;
  const bookings = await Booking.findAll({
    where: { passengerId, status: 'CONFIRMED' },
    attributes: ['id'],
    include: [{
      model: Trip,
      as: 'trip',
      required: true,
      where: { status: 'in_progress' },
      attributes: ['id', 'origin', 'destination', 'departureAt', 'status'],
    }],
    order: [[{ model: Trip, as: 'trip' }, 'departureAt', 'ASC']],
  });
  return bookings.flatMap((booking) => {
    const trip = booking.trip;
    if (!trip) return [];
    return [{
      bookingId: booking.id,
      tripId: trip.id,
      origin: trip.origin,
      destination: trip.destination,
      departureAt: trip.departureAt,
      status: trip.status,
    }];
  });
}

module.exports = { listActiveBookings };
