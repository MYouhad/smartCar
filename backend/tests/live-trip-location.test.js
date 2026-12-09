jest.mock('../src/models/trip', () => ({ findOne: jest.fn() }));
jest.mock('../src/models/booking', () => ({ findOne: jest.fn() }));
jest.mock('../src/models/live-trip-location', () => ({
  upsert: jest.fn(),
  findByPk: jest.fn(),
  destroy: jest.fn(),
}));
jest.mock('../src/repositories/driver-owner', () => ({
  findOwnerId: jest.fn(async (uid) => ({ driver: 'driver-id', passenger: 'passenger-id', outsider: 'other-id' }[uid] || null)),
}));

const Trip = require('../src/models/trip');
const Booking = require('../src/models/booking');
const LiveLocation = require('../src/models/live-trip-location');
const repository = require('../src/repositories/live-trip-location.repository');

beforeEach(() => jest.clearAllMocks());

test('only the active trip driver can publish and only confirmed passengers can view', async () => {
  Trip.findOne.mockResolvedValueOnce({ id: 't1' }).mockResolvedValueOnce({ id: 't1', driverId: 'driver-id' }).mockResolvedValueOnce(null);
  Booking.findOne.mockResolvedValueOnce({ id: 'b1' }).mockResolvedValueOnce(null);
  expect(await repository.canPublish('driver', 't1')).toBe(true);
  expect(Trip.findOne).toHaveBeenCalledWith(expect.objectContaining({ where: { id: 't1', driverId: 'driver-id', status: 'in_progress' } }));
  expect(await repository.canView('passenger', 't1')).toBe(true);
  expect(Booking.findOne).toHaveBeenCalledWith(expect.objectContaining({ where: { tripId: 't1', passengerId: 'passenger-id', status: 'CONFIRMED' } }));
  expect(await repository.canView('outsider', 't1')).toBe(false);
});

test('unauthorized or inactive-trip checks never delete persisted locations', async () => {
  Trip.findOne.mockResolvedValue(null);
  expect(await repository.canPublish('outsider', 't1')).toBe(false);
  expect(await repository.canView('outsider', 't1')).toBe(false);
  expect(LiveLocation.destroy).not.toHaveBeenCalled();
});

test('validates coordinates before persisting latest driver position', async () => {
  expect(repository.validCoordinates(91, 0)).toBe(false);
  expect(repository.validCoordinates(31.6, -8)).toBe(true);
  await expect(repository.save('t1', 91, 0)).rejects.toMatchObject({ statusCode: 400 });
  expect(LiveLocation.upsert).not.toHaveBeenCalled();
  await repository.save('t1', 31.6, -8);
  expect(LiveLocation.upsert).toHaveBeenCalledWith(expect.objectContaining({
    tripId: 't1', latitude: 31.6, longitude: -8,
  }));
});

test('removes stale locations instead of returning them to passengers', async () => {
  const destroy = jest.fn();
  LiveLocation.findByPk.mockResolvedValue({ latitude: 31, longitude: -8, updatedAt: new Date(0), destroy });
  expect(await repository.latest('t1', 60_001)).toBeNull();
  expect(destroy).toHaveBeenCalled();
});
