jest.mock('../src/models/trip', () => ({ findOne: jest.fn() }));
jest.mock('../src/models/booking', () => ({ findOne: jest.fn() }));
jest.mock('../src/models/live-trip-location', () => ({
  upsert: jest.fn(),
  findByPk: jest.fn(),
  findAll: jest.fn(),
  destroy: jest.fn(),
}));
jest.mock('../src/repositories/driver-owner', () => ({
  findOwnerId: jest.fn(async (uid) => ({ driver: 'driver-id', passenger: 'passenger-id', outsider: 'other-id' }[uid] || null)),
}));

const Trip = require('../src/models/trip');
const Booking = require('../src/models/booking');
const LiveLocation = require('../src/models/live-trip-location');
const repository = require('../src/repositories/live-trip-location.repository');
const sequelize = require('../src/config/database');

beforeEach(() => jest.clearAllMocks());
afterEach(() => jest.restoreAllMocks());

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
  const { Op } = require('sequelize');
  const staleAt = new Date(0);
  LiveLocation.findByPk.mockResolvedValue({ latitude: 31, longitude: -8, updatedAt: staleAt });
  LiveLocation.destroy.mockResolvedValue(1);
  expect(await repository.latest('t1', 60_001)).toBeNull();
  expect(LiveLocation.destroy).toHaveBeenCalledWith({ where: {
    tripId: 't1', updatedAt: { [Op.lt]: new Date(1) },
  } });
});

test('stale-read cleanup cannot delete a location refreshed after it was read', async () => {
  const { Op } = require('sequelize');
  let persistedUpdatedAt = new Date(0);
  LiveLocation.findByPk.mockImplementation(async () => {
    const staleSnapshot = { latitude: 31, longitude: -8, updatedAt: persistedUpdatedAt };
    persistedUpdatedAt = new Date('2026-12-10T12:00:00.000Z');
    return staleSnapshot;
  });
  LiveLocation.destroy.mockImplementation(async ({ where }) => (
    persistedUpdatedAt.getTime() < where.updatedAt[Op.lt].getTime() ? 1 : 0
  ));
  expect(await repository.latest('t1', 60_001)).toBeNull();
  expect(persistedUpdatedAt).toEqual(new Date('2026-12-10T12:00:00.000Z'));
  expect(LiveLocation.destroy).toHaveBeenCalledTimes(1);
});

test('terminate is idempotent for missing ids and forwards a transaction', async () => {
  const transaction = { id: 'tx' };
  LiveLocation.destroy.mockResolvedValue(1);
  expect(await repository.terminate(null, transaction)).toBe(0);
  expect(LiveLocation.destroy).not.toHaveBeenCalled();
  expect(await repository.terminate('trip-1', transaction)).toBe(1);
  expect(await repository.terminate('trip-1', transaction)).toBe(1);
  expect(LiveLocation.destroy).toHaveBeenNthCalledWith(1, {
    where: { tripId: 'trip-1' }, transaction,
  });
});

test('deletes stale candidates in a bounded batch and rechecks freshness atomically', async () => {
  const { Op } = require('sequelize');
  const now = new Date('2026-12-10T12:00:00.000Z');
  const cutoff = new Date(now.getTime() - repository.LOCATION_MAX_AGE_MS);
  LiveLocation.findAll.mockResolvedValue([{ tripId: 'stale-1' }, { tripId: 'stale-2' }]);
  LiveLocation.destroy.mockResolvedValue(1);

  expect(await repository.deleteExpired(now, 1000)).toBe(1);
  expect(LiveLocation.findAll).toHaveBeenCalledWith(expect.objectContaining({
    where: { updatedAt: { [Op.lt]: cutoff } },
    order: [['updatedAt', 'ASC']], limit: repository.CLEANUP_BATCH_SIZE,
  }));
  expect(LiveLocation.destroy).toHaveBeenCalledWith({ where: {
    tripId: { [Op.in]: ['stale-1', 'stale-2'] },
    updatedAt: { [Op.lt]: cutoff },
  } });
});

test('does not delete a candidate location refreshed after selection', async () => {
  const { Op } = require('sequelize');
  const now = new Date('2026-12-10T12:00:00.000Z');
  const cutoff = new Date(now.getTime() - repository.LOCATION_MAX_AGE_MS);
  LiveLocation.findAll.mockResolvedValue([{ tripId: 'refreshed-trip' }]);
  LiveLocation.destroy.mockResolvedValue(0);

  expect(await repository.deleteExpired(now)).toBe(0);
  expect(LiveLocation.destroy).toHaveBeenCalledWith({ where: {
    tripId: { [Op.in]: ['refreshed-trip'] },
    updatedAt: { [Op.lt]: cutoff },
  } });
});

test('serializes active-trip validation and location persistence in one row-locked transaction', async () => {
  const transaction = { LOCK: { UPDATE: 'UPDATE' } };
  const txSpy = jest.spyOn(sequelize, 'transaction').mockImplementation(async (operation) => operation(transaction));
  Trip.findOne.mockResolvedValue({ id: 't1' });
  LiveLocation.upsert.mockResolvedValue([{}, true]);
  const location = await repository.publish('driver', 't1', 31.6, -8);
  expect(txSpy).toHaveBeenCalledTimes(1);
  expect(Trip.findOne).toHaveBeenCalledWith(expect.objectContaining({
    where: { id: 't1', driverId: 'driver-id', status: 'in_progress' },
    transaction,
    lock: transaction.LOCK.UPDATE,
  }));
  expect(LiveLocation.upsert).toHaveBeenCalledWith(expect.objectContaining({ tripId: 't1' }), { transaction });
  expect(location).toMatchObject({ tripId: 't1', latitude: 31.6, longitude: -8 });
});
