jest.mock('nodemailer', () => ({}), { virtual: true });
jest.mock('../src/config/firebase', () => ({
  auth: () => ({
    verifyIdToken: async (token) => {
      if (token === 'good-token') return { uid: 'firebase-user' };
      if (token === 'driver-token') return { uid: 'firebase-driver' };
      if (token === 'outsider-token') return { uid: 'outsider' };
      throw new Error('invalid token');
    },
  }),
}));
jest.mock('../src/repositories/messaging/messaging.repository', () => ({
  canAccessConversation: jest.fn(async (uid, id) =>
    ['firebase-user', 'firebase-driver'].includes(uid) && id === 'confirmed-chat'),
  list: jest.fn(async () => []),
  getMessages: jest.fn(async () => []),
  sendMessage: jest.fn(),
  markConversationRead: jest.fn(),
}));

const http = require('http');
const WebSocket = global.WebSocket;
const app = require('../src/app');
const repository = require('../src/repositories/messaging/messaging.repository');
const controller = require('../src/modules/messaging/messaging.controller');
const { attachMessagingSocket } = require('../src/modules/messaging/messaging.socket');

let server;
let io;
let baseUrl;
let sockets;

function waitForMessage(socket, predicate, timeout = 3000) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('Timed out waiting for socket packet')), timeout);
    const listener = (event) => {
      const packet = String(event.data);
      if (!predicate(packet)) return;
      clearTimeout(timer);
      socket.removeEventListener('message', listener);
      resolve(packet);
    };
    socket.addEventListener('message', listener);
  });
}

async function connectSocket(token) {
  const socket = new WebSocket(baseUrl.replace('http', 'ws') + '/socket.io/?EIO=4&transport=websocket');
  sockets.push(socket);
  await waitForMessage(socket, (packet) => packet.startsWith('0'));
  socket.send(`40${JSON.stringify({ token })}`);
  await waitForMessage(socket, (packet) => packet.startsWith('40') || packet.startsWith('44'));
  return socket;
}

async function join(socket, conversationId, ackId = '1') {
  const ack = waitForMessage(socket, (packet) => packet.startsWith(`43${ackId}`));
  socket.send(`42${ackId}${JSON.stringify(['conversation:join', { conversationId }])}`);
  return JSON.parse((await ack).slice(ackId.length + 2))[0];
}

async function emitWithAck(socket, event, payload, ackId) {
  const ack = waitForMessage(socket, (packet) => packet.startsWith(`43${ackId}`));
  socket.send(`42${ackId}${JSON.stringify([event, payload])}`);
  return JSON.parse((await ack).slice(ackId.length + 2))[0];
}

async function postMessage(text, token = 'good-token') {
  return fetch(baseUrl + '/api/v1/messaging/conversations/confirmed-chat/messages', {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ text }),
  });
}

async function closeSocket(socket) {
  if (socket.readyState === WebSocket.CLOSED) return;
  await new Promise((resolve) => {
    socket.addEventListener('close', resolve, { once: true });
    if (socket.readyState < WebSocket.CLOSING) socket.close();
  });
}

beforeAll(async () => {
  server = http.createServer(app);
  io = attachMessagingSocket(server);
  controller.setMessagingSocket(io);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

beforeEach(() => { sockets = []; });

afterEach(async () => {
  for (const socket of sockets) if (socket.readyState < WebSocket.CLOSING) socket.close();
});

afterAll(async () => {
  await new Promise((resolve) => io.close(resolve));
  if (server.listening) await new Promise((resolve) => server.close(resolve));
});

test('establishes a real Socket.IO connection authenticated by a Firebase token', async () => {
  const socket = await connectSocket('good-token');
  expect(socket.readyState).toBe(WebSocket.OPEN);
});

test('permits authorized confirmed-booking room joins and denies other users or rooms', async () => {
  const socket = await connectSocket('good-token');
  expect(await join(socket, 'confirmed-chat')).toEqual({ ok: true });
  expect(await join(socket, 'other-chat', '2')).toEqual({
    ok: false,
    error: 'Conversation not found',
  });

  const outsider = await connectSocket('outsider-token');
  expect(await join(outsider, 'confirmed-chat', '3')).toEqual({
    ok: false,
    error: 'Conversation not found',
  });
});

test('requires joined membership and broadcasts server-authenticated typing identity', async () => {
  const sender = await connectSocket('good-token');
  expect(await emitWithAck(sender, 'typing:start', {
    conversationId: 'confirmed-chat', senderId: 'spoofed-user',
  }, '4')).toEqual({ ok: false, error: 'Conversation not found' });

  const recipient = await connectSocket('driver-token');
  expect(await join(sender, 'confirmed-chat')).toEqual({ ok: true });
  expect(await join(recipient, 'confirmed-chat', '2')).toEqual({ ok: true });
  const event = waitForMessage(recipient, (packet) => packet.includes('typing:start'));
  expect(await emitWithAck(sender, 'typing:start', {
    conversationId: 'confirmed-chat', senderId: 'spoofed-user',
  }, '3')).toEqual({ ok: true });
  const packet = await event;
  expect(packet).toContain('"senderId":"firebase-user"');
  expect(packet).not.toContain('spoofed-user');
});

test('preserves HTTP routes and emits only after REST message persistence resolves', async () => {
  const socket = await connectSocket('good-token');
  expect((await fetch(baseUrl + '/api/v1/health')).status).toBe(200);
  expect(await join(socket, 'confirmed-chat')).toEqual({ ok: true });

  let markCalled;
  const called = new Promise((resolve) => { markCalled = resolve; });
  let finishPersistence;
  repository.sendMessage.mockImplementationOnce(() => {
    markCalled();
    return new Promise((resolve) => { finishPersistence = resolve; });
  });
  const event = waitForMessage(socket, (packet) => packet.includes('message:new'), 4000);
  const responsePromise = fetch(baseUrl + '/api/v1/messaging/conversations/confirmed-chat/messages', {
    method: 'POST',
    headers: { Authorization: 'Bearer good-token', 'Content-Type': 'application/json' },
    body: JSON.stringify({ text: 'Stored first' }),
  });
  await called;
  expect(finishPersistence).toBeDefined();
  finishPersistence({
    id: 'message-1',
    conversationId: 'confirmed-chat',
    senderId: 'user-1',
    text: 'Stored first',
    sentAt: '2026-12-03T10:00:00.000Z',
  });
  expect((await responsePromise).status).toBe(201);
  const packet = await event;
  expect(packet).toContain('Stored first');
});

test('delivers each persisted message to both participants and rejoined recipient sessions only', async () => {
  repository.sendMessage.mockClear();
  const sender = await connectSocket('good-token');
  const recipientA = await connectSocket('driver-token');
  const recipientB = await connectSocket('driver-token');
  const outsider = await connectSocket('outsider-token');
  expect(await join(sender, 'confirmed-chat', '11')).toEqual({ ok: true });
  expect(await join(recipientA, 'confirmed-chat', '12')).toEqual({ ok: true });
  expect(await join(recipientB, 'confirmed-chat', '13')).toEqual({ ok: true });
  expect(await join(outsider, 'confirmed-chat', '14')).toMatchObject({ ok: false });

  const firstMessage = {
    id: 'two-client-message-1', conversationId: 'confirmed-chat',
    senderId: 'user-1', text: 'Live delivery', sentAt: '2026-12-08T10:00:00.000Z',
  };
  repository.sendMessage.mockResolvedValueOnce(firstMessage);
  const senderEvent = waitForMessage(sender, (packet) => packet.includes('message:new') && packet.includes(firstMessage.id));
  const recipientEventA = waitForMessage(recipientA, (packet) => packet.includes('message:new') && packet.includes(firstMessage.id));
  const recipientEventB = waitForMessage(recipientB, (packet) => packet.includes('message:new') && packet.includes(firstMessage.id));
  const outsiderEvent = waitForMessage(outsider, (packet) => packet.includes('message:new'), 250)
    .then(() => true, () => false);
  const response = await postMessage('Live delivery');
  expect(response.status).toBe(201);

  for (const packet of await Promise.all([senderEvent, recipientEventA, recipientEventB])) {
    const [event, message] = JSON.parse(packet.slice(packet.indexOf('[')));
    expect(event).toBe('message:new');
    expect(message).toMatchObject({ id: firstMessage.id, conversationId: 'confirmed-chat', senderId: 'user-1' });
  }
  expect(await outsiderEvent).toBe(false);
  expect(repository.sendMessage).toHaveBeenCalledTimes(1);

  await closeSocket(recipientB);
  const reconnectedRecipient = await connectSocket('driver-token');
  expect(await join(reconnectedRecipient, 'confirmed-chat', '15')).toEqual({ ok: true });
  const secondMessage = { ...firstMessage, id: 'two-client-message-2', text: 'After reconnect' };
  repository.sendMessage.mockResolvedValueOnce(secondMessage);
  const reconnectedEvent = waitForMessage(reconnectedRecipient, (packet) => packet.includes(secondMessage.id));
  const secondResponse = await postMessage('After reconnect');
  expect(secondResponse.status).toBe(201);
  const packet = await reconnectedEvent;
  expect(packet).toContain('"conversationId":"confirmed-chat"');
  expect(repository.sendMessage).toHaveBeenCalledTimes(2);
});

test('emits message:read over Socket.IO only after REST read persistence resolves', async () => {
  const socket = await connectSocket('good-token');
  expect(await join(socket, 'confirmed-chat')).toEqual({ ok: true });

  let markCalled;
  const called = new Promise((resolve) => { markCalled = resolve; });
  let finishRead;
  repository.markConversationRead.mockImplementationOnce(() => {
    markCalled();
    return new Promise((resolve) => { finishRead = resolve; });
  });
  const receiptEvent = waitForMessage(socket, (packet) => packet.includes('message:read'), 4000);
  const responsePromise = fetch(baseUrl + '/api/v1/messaging/conversations/confirmed-chat/read', {
    method: 'POST',
    headers: { Authorization: 'Bearer good-token' },
  });
  await called;
  expect(finishRead).toBeDefined();
  finishRead({
    conversationId: 'confirmed-chat',
    readerId: 'user-1',
    messageIds: ['message-1'],
    count: 1,
    readAt: '2026-12-03T10:05:00.000Z',
  });
  expect((await responsePromise).status).toBe(200);
  const packet = await receiptEvent;
  expect(packet).toContain('message:read');
  expect(packet).toContain('message-1');
});
