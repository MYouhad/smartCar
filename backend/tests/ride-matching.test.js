const { compatible } = require('../src/services/reservations/matching');
const schema = require('../src/validators/reservations/match');
const { price } = require('../src/validators/reservations/reservations.validator');

const request = {
  origin: { name: 'A', latitude: 30, longitude: -9 },
  destination: { name: 'B', latitude: 30.1, longitude: -9 },
  points: [[-9, 30], [-9, 30.1]],
  distanceKm: 12, durationMinutes: 15, durationSeconds: 900,
  seats: 2, price: 13.16, departure: new Date(Date.now() + 3600000).toISOString(),
};
const trip = {
  originLatitude: 30, originLongitude: -9, destinationLatitude: 30.1, destinationLongitude: -9,
  status: 'published', contributionDh: '13.16', departureAt: new Date(request.departure),
};

test('accepts route coordinates in longitude/latitude order and decimal offers', () => {
  expect(schema.validate(request).error).toBeUndefined();
  expect(price.validate({ price: 13.16 }).error).toBeUndefined();
  expect(compatible(request, trip)).toBe(true);
});

test.each([{ seats: 0 }, { seats: 5 }, { price: 1.234 }, { points: [[0, 91], [0, 0]] },
  { passengerId: 'forged' }, { status: 'accepted' }])('rejects invalid input %p', changes => {
  expect(schema.validate({ ...request, ...changes }).error).toBeDefined();
});

test.each([{ originLatitude: 31 }, { destinationLatitude: 30.13 }, { contributionDh: '13.17' },
  { status: 'cancelled' }, { departureAt: new Date(0) },
  { departureAt: new Date(Date.parse(request.departure) + 60000) }])('excludes incompatible trips %p', changes => {
  expect(compatible(request, { ...trip, ...changes })).toBe(false);
});
