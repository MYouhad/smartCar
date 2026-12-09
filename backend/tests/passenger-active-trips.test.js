const mockRows = [];
jest.mock('../src/models/booking', () => ({
  findAll: jest.fn(async (options) => mockRows
    .filter((row) => row.passengerId === options.where.passengerId && row.status === options.where.status)
    .filter((row) => row.trip && row.trip.status === options.include[0].where.status)
    .map(({ id, trip }) => ({ id, trip }))),
}));
jest.mock('../src/models/trip', () => ({}));
jest.mock('../src/repositories/driver-owner', () => ({
  findOwnerId: jest.fn(async (uid) => ({ passenger: 'p1', other: 'p2' }[uid] || null)),
}));

const Booking = require('../src/models/booking');
const { listActiveBookings } = require('../src/modules/live-trip-location/passenger-active-trips.repository');

beforeEach(() => {
  mockRows.splice(0, mockRows.length,
    { id: 'b-active-1', passengerId: 'p1', status: 'CONFIRMED', trip: { id: 't1', status: 'in_progress', origin: 'A', destination: 'B', departureAt: '2026-12-08T08:00:00Z' } },
    { id: 'b-active-2', passengerId: 'p1', status: 'CONFIRMED', trip: { id: 't2', status: 'in_progress', origin: 'C', destination: 'D', departureAt: '2026-12-08T09:00:00Z' } },
    { id: 'b-pending', passengerId: 'p1', status: 'PENDING', trip: { id: 'tp', status: 'in_progress' } },
    { id: 'b-cancelled', passengerId: 'p1', status: 'CANCELLED', trip: { id: 'tc', status: 'in_progress' } },
    { id: 'b-completed', passengerId: 'p1', status: 'CONFIRMED', trip: { id: 'td', status: 'completed' } },
    { id: 'b-published', passengerId: 'p1', status: 'CONFIRMED', trip: { id: 'tu', status: 'published' } },
    { id: 'b-other', passengerId: 'p2', status: 'CONFIRMED', trip: { id: 'to', status: 'in_progress' } },
    { id: 'b-missing-trip', passengerId: 'p1', status: 'CONFIRMED', trip: null },
  );
  jest.clearAllMocks();
});

test('returns only this passenger’s confirmed bookings for in-progress trips', async () => {
  await expect(listActiveBookings('passenger')).resolves.toEqual([
    { bookingId: 'b-active-1', tripId: 't1', origin: 'A', destination: 'B', departureAt: '2026-12-08T08:00:00Z', status: 'in_progress' },
    { bookingId: 'b-active-2', tripId: 't2', origin: 'C', destination: 'D', departureAt: '2026-12-08T09:00:00Z', status: 'in_progress' },
  ]);
  expect(Booking.findAll).toHaveBeenCalledWith(expect.objectContaining({
    where: { passengerId: 'p1', status: 'CONFIRMED' },
    attributes: ['id'],
    include: [expect.objectContaining({
      required: true,
      where: { status: 'in_progress' },
      attributes: ['id', 'origin', 'destination', 'departureAt', 'status'],
    })],
  }));
});

test('does not accept an unknown identity or return bookings with missing trip associations', async () => {
  await expect(listActiveBookings('unknown')).resolves.toBeNull();
  await expect(listActiveBookings('passenger')).resolves.not.toContainEqual(expect.objectContaining({ bookingId: 'b-missing-trip' }));
});
