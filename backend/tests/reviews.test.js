jest.mock('../src/config/firebase', () => ({
  auth: () => ({
    async verifyIdToken(token) {
      if (token !== 'passenger-a' && token !== 'driver-a') {
        throw new Error('Invalid token');
      }
      return { uid: token };
    },
  }),
}));

jest.mock('../src/services/reviews/reviews.service', () => ({
  create: jest.fn(async (uid, body) => ({
    id: 'review-a',
    tripId: body.tripId,
    reviewerId: uid,
    revieweeId: body.revieweeId,
    rating: body.rating,
    comment: body.comment || null,
  })),
  listByTrip: jest.fn(async (tripId) => tripId === 'missing' ? null : [{ id: 'review-a', tripId, rating: 5 }]),
  listByUser: jest.fn(async (userId) => userId === 'missing' ? null : [{ id: 'review-a', revieweeId: userId, rating: 5 }]),
  meSummary: jest.fn(async () => ({ averageRating: 4.5, reviewCount: 2 })),
  summaryForUser: jest.fn(async (userId) => userId === 'missing' ? null : ({ averageRating: 4.5, reviewCount: 2 })),
}));

const app = require('../src/app');

let server;
let baseUrl;

beforeAll(async () => {
  await new Promise((resolve, reject) => {
    server = app.listen(0, '127.0.0.1', resolve);
    server.once('error', reject);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}/api/v1/reviews`;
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

test('requires authentication for review routes', async () => {
  expect((await request('GET', '/me/summary', null)).status).toBe(401);
  expect((await request('GET', '/trip/11111111-1111-4111-8111-111111111111', 'invalid')).status).toBe(401);
});

test('validates review creation fields', async () => {
  expect((await request('POST', '', 'passenger-a', {
    tripId: 'not-a-uuid',
    revieweeId: '11111111-1111-4111-8111-111111111111',
    rating: 5,
  })).status).toBe(400);

  expect((await request('POST', '', 'passenger-a', {
    tripId: '11111111-1111-4111-8111-111111111111',
    revieweeId: '22222222-2222-4222-8222-222222222222',
    rating: 6,
  })).status).toBe(400);
});

test('creates a review and exposes trip/user summaries', async () => {
  const tripId = '11111111-1111-4111-8111-111111111111';
  const revieweeId = '22222222-2222-4222-8222-222222222222';
  const created = await request('POST', '', 'passenger-a', {
    tripId,
    revieweeId,
    rating: 5,
    comment: 'Great trip',
  });
  expect(created.status).toBe(201);
  expect(created.data).toMatchObject({ tripId, revieweeId, rating: 5, comment: 'Great trip' });

  expect((await request('GET', `/trip/${tripId}`, 'passenger-a')).status).toBe(200);
  expect((await request('GET', `/user/${revieweeId}`, 'passenger-a')).status).toBe(200);
  expect((await request('GET', '/me/summary', 'passenger-a')).status).toBe(200);
  expect((await request('GET', `/user/${revieweeId}/summary`, 'passenger-a')).status).toBe(200);
});
