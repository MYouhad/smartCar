jest.mock('../src/config/firebase', () => ({
  auth: () => ({ verifyIdToken: async (token) => {
    if (token === 'bad') throw new Error('invalid');
    return { uid: token };
  } }),
}));
jest.mock('nodemailer', () => ({}), { virtual: true });
jest.mock('../src/modules/live-trip-location/passenger-active-trips.repository', () => ({
  listActiveBookings: jest.fn(async (uid) => uid === 'passenger'
    ? [{ bookingId: 'b1', tripId: 't1', origin: 'A', destination: 'B', departureAt: '2026-12-08T08:00:00Z', status: 'in_progress' }]
    : null),
}));

const app = require('../src/app');
const repository = require('../src/modules/live-trip-location/passenger-active-trips.repository');
let server;
let baseUrl;

beforeAll(async () => {
  await new Promise((resolve, reject) => {
    server = app.listen(0, '127.0.0.1', resolve);
    server.once('error', reject);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}/api/v1/live-trips/active-bookings`;
});
afterAll(async () => {
  if (server?.listening) await new Promise((resolve) => server.close(resolve));
});

test('requires authentication and derives passenger identity from the verified token', async () => {
  expect((await fetch(baseUrl)).status).toBe(401);
  const response = await fetch(`${baseUrl}?passengerId=other`, {
    headers: { Authorization: 'Bearer passenger' },
  });
  expect(response.status).toBe(200);
  expect(await response.json()).toMatchObject({ trips: [{ tripId: 't1', origin: 'A', destination: 'B' }] });
  expect(repository.listActiveBookings).toHaveBeenCalledWith('passenger');
});
