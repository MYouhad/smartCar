jest.mock('../src/repositories/live-trip-location.repository', () => ({
  canPublish: jest.fn(async (uid) => uid === 'driver'),
  canView: jest.fn(async (uid) => uid === 'passenger'),
  publish: jest.fn(async (uid, tripId, latitude, longitude) => uid === 'driver'
    ? ({ tripId, latitude, longitude, updatedAt: new Date() }) : null),
  save: jest.fn(async (tripId, latitude, longitude) => ({ tripId, latitude, longitude, updatedAt: new Date() })),
  latest: jest.fn(async () => null),
  validCoordinates: (latitude, longitude) => latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180,
}));

const repository = require('../src/repositories/live-trip-location.repository');
const { attachLiveTripLocationSockets, roomFor } = require('../src/modules/live-trip-location/live-trip-location.socket');

test('restricts socket publishers and viewers and acknowledges saved locations', async () => {
  const io = { on: jest.fn(), to: jest.fn(() => ({ emit: jest.fn() })) };
  attachLiveTripLocationSockets(io);
  const handlers = {};
  const socket = {
    data: { firebaseUid: 'driver' },
    on: (event, callback) => { handlers[event] = callback; },
    join: jest.fn(),
    leave: jest.fn(),
    emit: jest.fn(),
  };
  io.on.mock.calls.find(([event]) => event === 'connection')[1](socket);

  const sent = jest.fn();
  await handlers['trip:location:update']({ tripId: 'trip-1', latitude: 31.6, longitude: -8 }, sent);
  expect(repository.publish).toHaveBeenCalledWith('driver', 'trip-1', 31.6, -8);
  expect(io.to).toHaveBeenCalledWith(roomFor('trip-1'));
  expect(sent).toHaveBeenCalledWith(expect.objectContaining({ ok: true }));

  const limited = jest.fn();
  await handlers['trip:location:update']({ tripId: 'trip-1', latitude: 31.61, longitude: -8 }, limited);
  expect(limited).toHaveBeenCalledWith({ ok: false, error: 'Location update rate exceeded' });

  socket.data.firebaseUid = 'outsider';
  const denied = jest.fn();
  await handlers['trip:location:update']({ tripId: 'trip-2', latitude: 31, longitude: -8 }, denied);
  expect(denied).toHaveBeenCalledWith(expect.objectContaining({ ok: false }));
  expect(repository.publish).toHaveBeenCalledTimes(1);
});

test('allows confirmed passengers to join and rejects outsiders', async () => {
  const io = { on: jest.fn(), to: jest.fn() };
  attachLiveTripLocationSockets(io);
  const handlers = {};
  const socket = {
    data: { firebaseUid: 'passenger' },
    on: (event, callback) => { handlers[event] = callback; },
    join: jest.fn(),
    leave: jest.fn(),
    emit: jest.fn(),
  };
  io.on.mock.calls.find(([event]) => event === 'connection')[1](socket);
  const allowed = jest.fn();
  await handlers['trip:location:join']({ tripId: 'trip-1' }, allowed);
  expect(socket.join).toHaveBeenCalledWith(roomFor('trip-1'));
  expect(allowed).toHaveBeenCalledWith({ ok: true, location: null });
  socket.data.firebaseUid = 'outsider';
  repository.canView.mockResolvedValueOnce(false);
  const denied = jest.fn();
  await handlers['trip:location:join']({ tripId: 'trip-1' }, denied);
  expect(denied).toHaveBeenCalledWith(expect.objectContaining({ ok: false }));
  expect(socket.join).toHaveBeenCalledTimes(1);
});

test('leaves the trip room if authorization expires during the asynchronous join', async () => {
  const io = { on: jest.fn(), to: jest.fn() };
  attachLiveTripLocationSockets(io);
  const handlers = {};
  const socket = {
    data: { firebaseUid: 'passenger' },
    on: (event, callback) => { handlers[event] = callback; },
    join: jest.fn().mockResolvedValue(undefined),
    leave: jest.fn().mockResolvedValue(undefined),
    emit: jest.fn(),
  };
  io.on.mock.calls.find(([event]) => event === 'connection')[1](socket);
  repository.canView.mockClear();
  repository.canView.mockResolvedValueOnce(true).mockResolvedValueOnce(false);
  const acknowledge = jest.fn();

  await handlers['trip:location:join']({ tripId: 'trip-1' }, acknowledge);

  expect(repository.canView).toHaveBeenCalledTimes(2);
  expect(socket.join).toHaveBeenCalledWith(roomFor('trip-1'));
  expect(socket.leave).toHaveBeenCalledWith(roomFor('trip-1'));
  expect(acknowledge).toHaveBeenCalledWith({ ok: false, error: 'Active trip access denied' });
});

test('notifies a previously active publisher when terminal status wins the publish race', async () => {
  const io = { on: jest.fn(), to: jest.fn(() => ({ emit: jest.fn() })) };
  attachLiveTripLocationSockets(io);
  const handlers = {};
  const socket = {
    data: { firebaseUid: 'driver' },
    on: (event, callback) => { handlers[event] = callback; },
    join: jest.fn().mockResolvedValue(undefined),
    leave: jest.fn().mockResolvedValue(undefined),
    emit: jest.fn(),
  };
  io.on.mock.calls.find(([event]) => event === 'connection')[1](socket);
  repository.canPublish.mockClear();
  repository.publish.mockClear();
  repository.canPublish.mockResolvedValueOnce(true).mockResolvedValueOnce(false);
  repository.publish.mockResolvedValueOnce({ tripId: 'trip-1', latitude: 31, longitude: -8, updatedAt: new Date() });
  jest.spyOn(Date, 'now').mockReturnValueOnce(2000).mockReturnValueOnce(4000);
  await handlers['trip:location:update']({ tripId: 'trip-1', latitude: 31, longitude: -8 }, jest.fn());
  const acknowledge = jest.fn();

  await handlers['trip:location:update']({ tripId: 'trip-1', latitude: 31, longitude: -8 }, acknowledge);

  expect(socket.emit).toHaveBeenCalledWith('trip:location:ended', { tripId: 'trip-1' });
  expect(socket.leave).toHaveBeenCalledWith(roomFor('trip-1'));
  expect(acknowledge).toHaveBeenCalledWith({ ok: false, error: 'Only the active trip driver can publish location' });
  jest.restoreAllMocks();
});
