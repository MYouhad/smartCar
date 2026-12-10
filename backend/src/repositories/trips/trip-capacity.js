const Booking = require('../../models/booking');

function confirmedSeatCount(bookings) {
  return bookings.reduce((total, booking) => (
    booking.status === 'CONFIRMED' ? total + Number(booking.seatsBooked) : total
  ), 0);
}

function remainingSeats(offeredSeats, confirmedSeats) {
  return Math.max(0, Number(offeredSeats) - confirmedSeats);
}

// Mutations must hold the trip lock before reading or locking its bookings.
function findConfirmedBookings(tripIds, transaction) {
  return Booking.findAll({
    where: { tripId: tripIds, status: 'CONFIRMED' },
    attributes: ['tripId', 'passengerId', 'status', 'seatsBooked'],
    transaction,
    lock: transaction?.LOCK.UPDATE,
  });
}

module.exports = { confirmedSeatCount, remainingSeats, findConfirmedBookings };
