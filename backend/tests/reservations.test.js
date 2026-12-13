jest.mock('../src/config/firebase', () => ({
  auth: () => ({
    async verifyIdToken(token) {
      if (!['passenger-a', 'passenger-b', 'driver-a', 'invalid'].includes(token) || token === 'invalid') {
        throw new Error('Invalid token');
      }
      return { uid: token };
    },
  }),
}));

jest.mock('../src/services/reservations/reservations.service', () => ({
  create: jest.fn(async (firebaseUid, body) => ({
    id: 'reservation-a',
    tripId: body.tripId,
    seatsBooked: body.seatsBooked,
    status: 'PENDING',
    passenger: { id: firebaseUid, fullName: 'Passenger', universityVerified: true },
  })),
  listMine: jest.fn(async () => []),
  listIncoming: jest.fn(async () => []),
  get: jest.fn(async (_firebaseUid, id) => ({ id, status: 'PENDING' })),
  cancel: jest.fn(async (_firebaseUid, id) => ({ id, status: 'CANCELLED' })),
  accept: jest.fn(async (_firebaseUid, id) => ({ id, status: 'CONFIRMED' })),
  reject: jest.fn(async (_firebaseUid, id, reason) => ({
    id,
    status: 'REJECTED',
    rejectionReason: reason,
  })),
}));

const app = require('../src/app');

let server;
let baseUrl;

beforeAll(async () => {
  await new Promise((resolve, reject) => {
    server = app.listen(0, '127.0.0.1', resolve);
    server.once('error', reject);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}/api/v1/reservations`;
});

afterAll(async () => {
  if (server?.listening) {
    await new Promise((resolve, reject) =>
      server.close((error) => (error ? reject(error) : resolve())));
  }
});

async function request(method, path, token, body) {
  const headers = token ? { Authorization: `Bearer ${token}` } : {};
  if (body) headers['Content-Type'] = 'application/json';
  const response = await fetch(baseUrl + path, {
    method,
    headers,
    body: body && JSON.stringify(body),
  });
  return { status: response.status, data: await response.json() };
}

test('requires authentication for reservation routes', async () => {
  expect((await request('GET', '/me', null)).status).toBe(401);
  expect((await request('GET', '/me', 'invalid')).status).toBe(401);
});

test('validates reservation creation', async () => {
  expect((await request('POST', '', 'passenger-a', {
    tripId: 'not-a-uuid',
    seatsBooked: 1,
  })).status).toBe(400);

  expect((await request('POST', '', 'passenger-a', {
    tripId: '11111111-1111-4111-8111-111111111111',
    seatsBooked: 0,
  })).status).toBe(400);
});

test('ordinary bookings cannot bypass matching by submitting an offer', async () => {
  expect((await request('POST', '', 'passenger-a', {
    tripId: '11111111-1111-4111-8111-111111111111', seatsBooked: 2, offered_price: 25,
  })).status).toBe(400);
});

test('creates a pending reservation', async () => {
  const result = await request('POST', '', 'passenger-a', {
    tripId: '11111111-1111-4111-8111-111111111111',
    seatsBooked: 2,
  });

  expect(result.status).toBe(201);
  expect(result.data).toMatchObject({
    id: 'reservation-a',
    seatsBooked: 2,
    status: 'PENDING',
  });
});

test('supports passenger, driver, accept, reject and cancel actions', async () => {
  expect((await request('GET', '/me', 'passenger-a')).status).toBe(200);
  expect((await request('GET', '/driver/incoming', 'driver-a')).status).toBe(200);
  expect((await request('PATCH', '/reservation-a/accept', 'driver-a', {})).status).toBe(200);
  expect((await request('PATCH', '/reservation-a/reject', 'driver-a', { reason: 'No longer available' })).status).toBe(200);
  expect((await request('PATCH', '/reservation-a/cancel', 'passenger-a', {})).status).toBe(200);
});
