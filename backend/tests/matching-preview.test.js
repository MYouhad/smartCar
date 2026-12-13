const repo = require('../src/repositories/reservations/reservations.repository');
const Booking = require('../src/models/booking');
const User = require('../src/services/authentication/authentication.service').User;
const Vehicle = require('../src/models/vehicle');
const { preview } = require('../src/services/reservations/matching');

let row;
beforeEach(() => {
  row = {
    match: { id: 'request', passengerId: 'p', status: 'offers_received',
      itinerary: { seats: 2, price: 13.16, origin: { latitude: 30, longitude: -9 },
        destination: { latitude: 30.1, longitude: -9 } } },
    booking: { id: 'offer', passengerId: 'p', seatsBooked: 2, offeredPrice: '13.16',
      driverPrice: '13.16', status: 'PENDING' },
    trip: { id: 'trip', driverId: 'd', vehicleId: 'car', seats: 3,
      departureAt: new Date(Date.now() + 3600000), contributionDh: 10, status: 'published',
      originLatitude: 30, originLongitude: -9, destinationLatitude: 30.1, destinationLongitude: -9,
      getDriver: async () => ({ id: 'd' }), getVehicle: async () => ({ make: 'Test' }) },
  };
  jest.spyOn(repo, 'transaction').mockImplementation(fn => fn({ LOCK: { UPDATE: 'UPDATE' } }));
  jest.spyOn(repo, 'resolveVerifiedUserId').mockResolvedValue('p');
  jest.spyOn(repo, 'findTripAndBookingForUpdate').mockResolvedValue(row);
  jest.spyOn(Vehicle, 'findOne').mockResolvedValue({});
  jest.spyOn(User, 'findOne').mockResolvedValue({});
  jest.spyOn(Booking, 'findAll').mockResolvedValue([]);
});
afterEach(() => jest.restoreAllMocks());

test('preview gives exact booking terms without confirmation', async () => {
  await expect(preview('uid', 'request', 'offer')).resolves.toMatchObject({
    id: 'offer', requestedSeats: 2, price: 13.16, total: 26.32,
  });
  expect(row.booking.status).toBe('PENDING');
});
test('rejects wrong group or passenger', async () => {
  await expect(preview('uid', 'other', 'offer')).rejects.toMatchObject({ statusCode: 404 });
  row.booking.passengerId = 'other';
  await expect(preview('uid', 'request', 'offer')).rejects.toMatchObject({ statusCode: 404 });
});
test.each(['withdrawn', 'expired', 'capacity', 'suspended', 'cancelled', 'unanswered'])('rejects %s', async reason => {
  if (reason === 'withdrawn') row.booking.status = 'REJECTED';
  if (reason === 'expired') row.trip.departureAt = new Date(0);
  if (reason === 'capacity') Booking.findAll.mockResolvedValue([{ status: 'CONFIRMED', seatsBooked: 2 }]);
  if (reason === 'suspended') User.findOne.mockResolvedValue(null);
  if (reason === 'cancelled') row.match.status = 'cancelled';
  if (reason === 'unanswered') row.booking.driverPrice = null;
  await expect(preview('uid', 'request', 'offer')).rejects.toMatchObject({ statusCode: 409 });
});
