jest.mock('../src/config/firebase', () => ({
  auth: () => ({
    verifyIdToken: async (token) => ({
      uid: ({ driver: 'driver-user', passenger: 'passenger-user', outsider: 'outsider-user', wrongDriver: 'wrong-driver-user' })[token] || 'unknown',
    }),
  }),
}));
jest.mock('../src/repositories/messaging/messaging.repository', () => ({
  canAccessConversation: jest.fn(async () => false),
}));
jest.mock('../src/services/authentication/authentication.service', () => ({
  User: { findOne: jest.fn(async ({ where }) => mockUsers.get(where.firebaseUid) || null) },
}));
jest.mock('../src/models/trip', () => ({
  findOne: jest.fn(async ({ where }) => {
    const trip = mockTrip;
    return trip && Object.entries(where).every(([key, value]) => trip[key] === value) ? trip : null;
  }),
}));
jest.mock('../src/models/booking', () => ({
  findOne: jest.fn(async ({ where }) => {
    const booking = mockBooking;
    return booking && Object.entries(where).every(([key, value]) => booking[key] === value) ? booking : null;
  }),
}));
jest.mock('../src/models/live-trip-location', () => ({
  upsert: jest.fn(async (location) => mockLocations.set(location.tripId, location)),
  destroy: jest.fn(async ({ where }) => mockLocations.delete(where.tripId) ? 1 : 0),
  findByPk: jest.fn(async (tripId) => {
    const location = mockLocations.get(tripId);
    return location ? { ...location, destroy: jest.fn(async () => mockLocations.delete(tripId)) } : null;
  }),
  destroy: jest.fn(async ({ where }) => mockLocations.delete(where.tripId)),
}));

const http = require('http');
const WebSocket = global.WebSocket;
const { attachMessagingSocket } = require('../src/modules/messaging/messaging.socket');
const { attachLiveTripLocationSockets } = require('../src/modules/live-trip-location/live-trip-location.socket');
const { roomFor } = require('../src/modules/live-trip-location/live-trip-location.socket');
const { terminateTripLocation } = require('../src/modules/live-trip-location/live-trip-location.cleanup');
const repository = require('../src/repositories/live-trip-location.repository');
const locationModel = require('../src/models/live-trip-location');

let io;
let server;
let baseUrl;
let clients;
const mockLocations = new Map();
const mockActiveTripId = 'active-trip';
const mockUsers = new Map();
let mockTrip;
let mockBooking;

function packet(socket, predicate, timeout = 3000) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('Socket packet timeout')), timeout);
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

async function connect(name) {
  const socket = new WebSocket(baseUrl.replace('http', 'ws') + '/socket.io/?EIO=4&transport=websocket');
  clients.push(socket);
  await packet(socket, (value) => value.startsWith('0'));
  socket.send(`40${JSON.stringify({ token: name })}`);
  await packet(socket, (value) => value.startsWith('40'));
  return socket;
}

async function emitAck(socket, event, data, id) {
  const response = packet(socket, (value) => value.startsWith(`43${id}`));
  socket.send(`42${id}${JSON.stringify([event, data])}`);
  return JSON.parse((await response).slice(id.length + 2))[0];
}

beforeAll(async () => {
  server = http.createServer();
  io = attachMessagingSocket(server);
  attachLiveTripLocationSockets(io);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});
beforeEach(() => {
  clients = [];
  mockLocations.clear();
  mockUsers.clear();
  mockUsers.set('driver-user', { id: 'driver-user', firebaseUid: 'driver-user' });
  mockUsers.set('passenger-user', { id: 'passenger-user', firebaseUid: 'passenger-user' });
  mockUsers.set('outsider-user', { id: 'outsider-user', firebaseUid: 'outsider-user' });
  mockUsers.set('wrong-driver-user', { id: 'wrong-driver-user', firebaseUid: 'wrong-driver-user' });
  mockTrip = { id: mockActiveTripId, driverId: 'driver-user', status: 'in_progress' };
  mockBooking = { id: 'confirmed-booking', tripId: mockActiveTripId, passengerId: 'passenger-user', status: 'CONFIRMED' };
  repository.publish = jest.fn(async (uid, tripId, latitude, longitude) =>
    await repository.canPublish(uid, tripId)
      ? repository.save(tripId, latitude, longitude)
      : null);
});
afterEach(async () => {
  await Promise.all(clients.map((client) => new Promise((resolve) => {
    if (client.readyState === WebSocket.CLOSED) return resolve();
    client.addEventListener('close', resolve, { once: true });
    if (client.readyState < WebSocket.CLOSING) client.close();
  })));
});
afterAll(async () => {
  await new Promise((resolve) => io.close(resolve));
  if (server.listening) await new Promise((resolve) => server.close(resolve));
});

test('streams driver locations to confirmed passengers, rejects unauthorized users and validates/rate limits updates', async () => {
  const driver = await connect('driver');
  const passenger = await connect('passenger');
  const otherDriver = await connect('wrongDriver');
  const outsider = await connect('outsider');

  expect(await emitAck(passenger, 'trip:location:join', { tripId: mockActiveTripId }, '1'))
    .toMatchObject({ ok: true, location: null });
  mockBooking.status = 'PENDING';
  expect(await emitAck(passenger, 'trip:location:join', { tripId: mockActiveTripId }, '8'))
    .toMatchObject({ ok: false, error: 'Active trip access denied' });
  mockBooking.status = 'CONFIRMED';
  expect(await emitAck(otherDriver, 'trip:location:join', { tripId: mockActiveTripId }, '2'))
    .toMatchObject({ ok: false });
  expect(await emitAck(outsider, 'trip:location:join', { tripId: mockActiveTripId }, '3'))
    .toMatchObject({ ok: false });
  expect(await emitAck(driver, 'trip:location:update', {
    tripId: 'someone-elses-trip', latitude: 31, longitude: -8,
  }, '4')).toMatchObject({ ok: false });
  mockTrip.status = 'published';
  expect(await emitAck(driver, 'trip:location:update', {
    tripId: mockActiveTripId, latitude: 31, longitude: -8,
  }, '9')).toMatchObject({ ok: false, error: 'Only the active trip driver can publish location' });
  mockTrip.status = 'in_progress';
  expect(await emitAck(driver, 'trip:location:update', {
    tripId: mockActiveTripId, latitude: 91, longitude: -8,
  }, '5')).toMatchObject({ ok: false });

  const updateEvent = packet(passenger, (value) => value.includes('driver:location'));
  expect(await emitAck(driver, 'trip:location:update', {
    tripId: mockActiveTripId, latitude: 31.6, longitude: -8.0,
  }, '6')).toMatchObject({ ok: true });
  expect(await updateEvent).toContain('31.6');
  expect(await emitAck(driver, 'trip:location:update', {
    tripId: mockActiveTripId, latitude: 31.61, longitude: -8.01,
  }, '7')).toMatchObject({ ok: false, error: 'Location update rate exceeded' });
  expect(locationModel.upsert).toHaveBeenCalledTimes(1);
});

test('joining after publish receives the latest fresh position; disconnect leaves the room and stale positions are omitted', async () => {
  const driver = await connect('driver');
  expect(await emitAck(driver, 'trip:location:update', {
    tripId: mockActiveTripId, latitude: 31.6, longitude: -8,
  }, '10')).toMatchObject({ ok: true });

  const passenger = await connect('passenger');
  expect(await emitAck(passenger, 'trip:location:join', { tripId: mockActiveTripId }, '11'))
    .toMatchObject({ ok: true, location: { latitude: 31.6, longitude: -8 } });
  const closed = new Promise((resolve) => passenger.addEventListener('close', resolve, { once: true }));
  passenger.close();
  await closed;
  for (let attempt = 0; attempt < 20 && io.sockets.adapter.rooms.has(roomFor(mockActiveTripId)); attempt += 1) {
    await new Promise((resolve) => setTimeout(resolve, 10));
  }
  expect(io.sockets.adapter.rooms.get(roomFor(mockActiveTripId))?.size).toBe(1);

  mockLocations.get(mockActiveTripId).updatedAt = new Date(Date.now() - 61_000);
  const reconnected = await connect('passenger');
  expect(await emitAck(reconnected, 'trip:location:join', { tripId: mockActiveTripId }, '12'))
    .toMatchObject({ ok: true, location: null });
  expect(mockLocations.has(mockActiveTripId)).toBe(false);
});

test('terminal trip notifies driver and passenger, evicts both, and rejects later access', async () => {
  const driver = await connect('driver');
  const passenger = await connect('passenger');
  expect(await emitAck(passenger, 'trip:location:join', { tripId: mockActiveTripId }, '31')).toMatchObject({ ok: true });
  expect(await emitAck(driver, 'trip:location:update', { tripId: mockActiveTripId, latitude: 31.6, longitude: -8 }, '32')).toMatchObject({ ok: true });
  const driverEnded = packet(driver, (value) => value.includes('trip:location:ended'));
  const passengerEnded = packet(passenger, (value) => value.includes('trip:location:ended'));
  mockTrip.status = 'completed';
  await terminateTripLocation(mockActiveTripId);
  expect(await driverEnded).toContain(mockActiveTripId);
  expect(await passengerEnded).toContain(mockActiveTripId);
  expect(io.sockets.adapter.rooms.get(roomFor(mockActiveTripId))).toBeUndefined();
  expect(mockLocations.has(mockActiveTripId)).toBe(false);
  expect(await emitAck(driver, 'trip:location:update', { tripId: mockActiveTripId, latitude: 31.61, longitude: -8 }, '33')).toMatchObject({ ok: false });
  expect(await emitAck(passenger, 'trip:location:join', { tripId: mockActiveTripId }, '34')).toMatchObject({ ok: false });
});
