jest.mock('../src/config/firebase', () => ({
  auth: () => ({ verifyIdToken: async (token) => ({ uid: token }) }),
  messaging: () => ({ sendEachForMulticast: jest.fn() }),
}));
jest.mock('../src/repositories/driver-owner', () => ({
  findOwnerId: jest.fn(async (uid) => ({ recipient: 'user-1', other: 'user-2' }[uid] || null)),
}));
jest.mock('../src/repositories/messaging/messaging.repository', () => ({ canAccessConversation: jest.fn(async () => false) }));
jest.mock('../src/models/notification', () => ({
  create: jest.fn(async (value) => ({ id: 'persisted-1', ...value, createdAt: '2026-12-08T00:00:00.000Z', readAt: null })),
  findOrCreate: jest.fn(),
}));
jest.mock('../src/models/device-token', () => ({ findAll: jest.fn(async () => []), destroy: jest.fn() }));

const http = require('http');
const WebSocket = global.WebSocket;
const { attachMessagingSocket } = require('../src/modules/messaging/messaging.socket');
const { attachNotificationSockets, setNotificationSocketServer, roomFor } = require('../src/modules/notifications/notification.socket');
const { createForUser } = require('../src/services/notifications/push-notification.service');
const Notification = require('../src/models/notification');

let server;
let io;
let baseUrl;
let clients;

function packet(socket, predicate, timeout = 3000) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`Socket packet timeout ${predicate}`)), timeout);
    const listener = (event) => {
      const value = String(event.data);
      if (!predicate(value)) return;
      clearTimeout(timer);
      socket.removeEventListener('message', listener);
      resolve(value);
    };
    socket.addEventListener('message', listener);
  });
}

async function connect(uid, expectedSessions = 1) {
  const socket = new WebSocket(`${baseUrl.replace('http', 'ws')}/socket.io/?EIO=4&transport=websocket`);
  clients.push(socket);
  await packet(socket, (value) => value.startsWith('0'));
  socket.send(`40${JSON.stringify({ token: uid })}`);
  await packet(socket, (value) => value.startsWith('40'));
  const userId = uid === 'recipient' ? 'user-1' : 'user-2';
  for (let attempt = 0; attempt < 100 && (io.sockets.adapter.rooms.get(roomFor(userId))?.size || 0) < expectedSessions; attempt += 1) {
    await new Promise((resolve) => setTimeout(resolve, 10));
  }
  expect(io.sockets.adapter.rooms.get(roomFor(userId))?.size).toBe(expectedSessions);
  return socket;
}

async function nextNotification(socket) {
  const value = await packet(socket, (packetValue) => packetValue.includes('notification:new'));
  return JSON.parse(value.slice(value.indexOf('[')))[1];
}

beforeAll(async () => {
  server = http.createServer();
  io = attachMessagingSocket(server);
  attachNotificationSockets(io);
  setNotificationSocketServer(io);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

beforeEach(() => { clients = []; jest.clearAllMocks(); });

afterEach(async () => Promise.all(clients.map((client) => new Promise((resolve) => {
  if (client.readyState === WebSocket.CLOSED) return resolve();
  client.addEventListener('close', resolve, { once: true });
  if (client.readyState < WebSocket.CLOSING) client.close();
}))));

afterAll(async () => {
  await new Promise((resolve) => io.close(resolve));
  if (server.listening) await new Promise((resolve) => server.close(resolve));
});

test('persisted notification reaches every recipient session and no other user session', async () => {
  const recipientA = await connect('recipient');
  const other = await connect('other');
  const recipientB = await connect('recipient', 2);
  const eventA = nextNotification(recipientA);
  const eventB = nextNotification(recipientB);
  const persisted = await createForUser('user-1', { title: 'Trip', body: 'Started', data: { tripId: 't1' } });
  expect(Notification.create).toHaveBeenCalledTimes(1);
  await expect(eventA).resolves.toMatchObject({ id: persisted.id, title: 'Trip', data: { tripId: 't1' } });
  await expect(eventB).resolves.toMatchObject({ id: persisted.id });
  await expect(packet(other, (value) => value.includes('notification:new'), 250)).rejects.toThrow('Socket packet timeout');
});
