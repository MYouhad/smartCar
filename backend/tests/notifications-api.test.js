jest.mock('nodemailer', () => ({}), { virtual: true });
jest.mock('../src/config/firebase', () => ({
  auth: () => ({
    verifyIdToken: async (token) => {
      if (token === 'valid') return { uid: 'firebase-user' };
      throw new Error('invalid');
    },
  }),
}));
jest.mock('../src/repositories/notifications/notifications.repository', () => ({
  registerToken: jest.fn(async (uid, token, platform) => ({ uid, token, platform })),
  unregisterToken: jest.fn(async () => false),
  list: jest.fn(async () => ({
    notifications: [{ id: 'n1', title: 'Ride', readAt: null }],
    unreadCount: 3,
    hasMore: true,
    nextCursor: 'next-page',
  })),
  markRead: jest.fn(async (_uid, id) => id === 'n1' ? { id, readAt: '2026-12-03T10:00:00.000Z' } : null),
}));

const app = require('../src/app');
let server;
let baseUrl;

beforeEach(() => jest.clearAllMocks());

beforeAll(async () => {
  await new Promise((resolve, reject) => {
    server = app.listen(0, '127.0.0.1', resolve);
    server.once('error', reject);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}/api/v1/notifications`;
});
afterAll(async () => {
  if (server?.listening) await new Promise((resolve, reject) =>
    server.close((error) => error ? reject(error) : resolve()));
});

async function request(method, path, token = 'valid', body) {
  const response = await fetch(baseUrl + path, {
    method,
    headers: {
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(body ? { 'Content-Type': 'application/json' } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  return { status: response.status, data: await response.json() };
}

test('requires Firebase authentication and exposes authenticated notification operations', async () => {
  expect((await request('GET', '/', null)).status).toBe(401);
  expect(await request('POST', '/device-tokens', 'valid', {
    token: 'fcm-token',
    platform: 'android',
  })).toMatchObject({ status: 200, data: { uid: 'firebase-user', token: 'fcm-token' } });
  expect(await request('DELETE', '/device-tokens', 'valid', { token: 'fcm-token' }))
    .toMatchObject({ status: 200, data: { removed: false } });
  expect(await request('GET', '/')).toMatchObject({
    status: 200,
    data: {
      notifications: [{ id: 'n1' }],
      unreadCount: 3,
      hasMore: true,
      nextCursor: 'next-page',
    },
  });
  expect(await request('PATCH', '/n1/read')).toMatchObject({ status: 200, data: { id: 'n1' } });
  expect((await request('PATCH', '/other/read')).status).toBe(404);
});

test('passes validated pagination query and unread summary through the inbox API', async () => {
  const response = await request('GET', '/?limit=2&cursor=cursor-value');

  expect(response).toMatchObject({
    status: 200,
    data: { unreadCount: 3, hasMore: true, nextCursor: 'next-page' },
  });
  expect(require('../src/repositories/notifications/notifications.repository').list)
    .toHaveBeenCalledWith('firebase-user', { limit: 2, cursor: 'cursor-value' });
});

test.each(['/?limit=0', '/?limit=51', '/?limit=large', '/?unknown=value'])(
  'rejects invalid inbox pagination query %s',
  async (path) => {
    const response = await request('GET', path);
    expect(response.status).toBe(400);
  },
);

test('validates device tokens and platform values', async () => {
  expect((await request('POST', '/device-tokens', 'valid', { token: ' ' })).status).toBe(400);
  expect((await request('POST', '/device-tokens', 'valid', {
    token: 'valid-token',
    platform: 'desktop',
  })).status).toBe(400);
});
