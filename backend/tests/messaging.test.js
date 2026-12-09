jest.mock('../src/config/firebase', () => ({
  auth: () => ({ async verifyIdToken(token) { if (token === 'bad') throw new Error(); return { uid: token }; } }),
}));
jest.mock('nodemailer', () => ({}), { virtual: true });

jest.mock('../src/repositories/messaging/messaging.repository', () => ({
  list: jest.fn(async (uid) => uid === 'passenger' ? [{ id: 'c1', bookingId: 'b1', unreadCount: 2 }] : []),
  getMessages: jest.fn(async (uid, id) => uid === 'passenger' && id === 'c1' ? { messages: [{ id: 'm1', text: 'Hello' }], hasMore: false, nextCursor: null } : null),
  sendMessage: jest.fn(async (uid, id, text) => uid === 'passenger' && id === 'c1' ? { id: 'm2', text } : null),
  markConversationRead: jest.fn(async (uid, id) => uid === 'passenger' && id === 'c1'
    ? { conversationId: 'c1', readerId: 'p1', messageIds: ['m1'], count: 1, readAt: '2026-12-03T10:05:00.000Z' }
    : null),
}));

const app = require('../src/app');
let server;
let baseUrl;
beforeAll(async () => {
  await new Promise((resolve, reject) => { server = app.listen(0, '127.0.0.1', resolve); server.once('error', reject); });
  baseUrl = `http://127.0.0.1:${server.address().port}/api/v1/messaging`;
});
afterAll(async () => {
  if (server?.listening) await new Promise((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
});

async function request(method, path, token = 'passenger', body) {
  const response = await fetch(baseUrl + path, {
    method,
    headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}), ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  return { status: response.status, data: response.status === 204 ? null : await response.json() };
}

test('lists conversations and requires authentication', async () => {
  expect(await request('GET', '/conversations')).toMatchObject({
    status: 200,
    data: { conversations: [{ id: 'c1', unreadCount: 2 }] },
  });
  expect((await request('GET', '/conversations', null)).status).toBe(401);
});

test('gets and sends messages only when repository authorizes the conversation', async () => {
  expect(await request('GET', '/conversations/c1/messages')).toMatchObject({ status: 200, data: { messages: [{ id: 'm1' }], hasMore: false, nextCursor: null } });
  expect(await request('POST', '/conversations/c1/messages', 'passenger', { text: 'Hi' })).toMatchObject({ status: 201, data: { text: 'Hi' } });
  expect((await request('GET', '/conversations/c1/messages', 'driver')).status).toBe(404);
  expect((await request('POST', '/conversations/c1/messages', 'driver', { text: 'Hi' })).status).toBe(404);
});

test('rejects empty messages', async () => {
  expect((await request('POST', '/conversations/c1/messages', 'passenger', { text: '  ' })).status).toBe(400);
});

test('validates message page limits and returns pagination metadata', async () => {
  const page = await request('GET', '/conversations/c1/messages?limit=20&cursor=older');
  expect(page).toMatchObject({ status: 200, data: { hasMore: false, nextCursor: null } });
  expect((await request('GET', '/conversations/c1/messages?limit=101')).status).toBe(400);
  expect((await request('GET', '/conversations/c1/messages?limit=0')).status).toBe(400);
  expect((await request('GET', '/conversations/c1/messages?cursor=' + 'x'.repeat(257))).status).toBe(400);
});

test('marks conversation messages read only for authorized participants', async () => {
  expect((await request('POST', '/conversations/c1/read', null)).status).toBe(401);
  expect((await request('POST', '/conversations/c1/read', 'driver')).status).toBe(404);
  expect(await request('POST', '/conversations/c1/read', 'passenger')).toMatchObject({
    status: 200,
    data: { conversationId: 'c1', readerId: 'p1', messageIds: ['m1'], count: 1 },
  });
});
