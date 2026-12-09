jest.mock('../src/repositories/live-trip-location.repository', () => ({
  canPublish: jest.fn(async (uid) => uid === 'driver'),
  canView: jest.fn(async (uid) => uid === 'passenger'),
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
  };
  io.on.mock.calls.find(([event]) => event === 'connection')[1](socket);

  const sent = jest.fn();
  await handlers['trip:location:update']({ tripId: 'trip-1', latitude: 31.6, longitude: -8 }, sent);
  expect(repository.canPublish).toHaveBeenCalledWith('driver', 'trip-1');
  expect(repository.save).toHaveBeenCalledWith('trip-1', 31.6, -8);
  expect(io.to).toHaveBeenCalledWith(roomFor('trip-1'));
  expect(sent).toHaveBeenCalledWith(expect.objectContaining({ ok: true }));

  const limited = jest.fn();
  await handlers['trip:location:update']({ tripId: 'trip-1', latitude: 31.61, longitude: -8 }, limited);
  expect(limited).toHaveBeenCalledWith({ ok: false, error: 'Location update rate exceeded' });

  socket.data.firebaseUid = 'outsider';
  repository.canPublish.mockResolvedValueOnce(false);
  const denied = jest.fn();
  await handlers['trip:location:update']({ tripId: 'trip-2', latitude: 31, longitude: -8 }, denied);
  expect(denied).toHaveBeenCalledWith(expect.objectContaining({ ok: false }));
  expect(repository.save).toHaveBeenCalledTimes(1);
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
