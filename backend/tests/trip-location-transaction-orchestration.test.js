jest.mock('../src/repositories/vehicles/vehicles.repository', () => ({}));
jest.mock('../src/repositories/trips/trips.repository', () => ({
  tripsRepository: {
    find: jest.fn(),
    setStatus: jest.fn(),
    transaction: jest.fn(),
  },
}));
jest.mock('../src/modules/live-trip-location/live-trip-location.cleanup', () => ({
  clearTripLocation: jest.fn(),
  notifyTripEndedSafely: jest.fn(),
}));

const { tripsRepository } = require('../src/repositories/trips/trips.repository');
const cleanup = require('../src/modules/live-trip-location/live-trip-location.cleanup');
const trips = require('../src/services/trips/trips.service');

const activeTrip = () => ({
  id: 'trip-1', status: 'in_progress',
  details: { departureAt: new Date(Date.now() - 60_000).toISOString() },
});

beforeEach(() => {
  jest.clearAllMocks();
  tripsRepository.find.mockResolvedValue(activeTrip());
  tripsRepository.setStatus.mockImplementation(async (_owner, _id, status) => ({ id: 'trip-1', status }));
});

test('unit orchestration waits for successful transaction completion before notification', async () => {
  const transaction = { marker: 'unit transaction' };
  let finishTransaction;
  let operationFinished;
  const finished = new Promise((resolve) => { operationFinished = resolve; });
  tripsRepository.transaction.mockImplementation(async (operation) => {
    const result = await operation(transaction);
    operationFinished();
    await new Promise((resolve) => { finishTransaction = resolve; });
    return result;
  });

  const completed = trips.complete('driver', 'trip-1');
  await finished;
  expect(cleanup.clearTripLocation).toHaveBeenCalledWith('trip-1', transaction);
  expect(cleanup.notifyTripEndedSafely).not.toHaveBeenCalled();
  finishTransaction();
  await expect(completed).resolves.toMatchObject({ status: 'completed' });
  expect(cleanup.notifyTripEndedSafely).toHaveBeenCalledWith('trip-1');
});

test('unit orchestration skips notification when the transaction rolls back', async () => {
  const transaction = { marker: 'rolled back transaction' };
  tripsRepository.transaction.mockImplementation(async (operation) => {
    await operation(transaction);
    throw new Error('commit failed; rolled back');
  });

  await expect(trips.complete('driver', 'trip-1')).rejects.toThrow('rolled back');
  expect(cleanup.clearTripLocation).toHaveBeenCalledWith('trip-1', transaction);
  expect(cleanup.notifyTripEndedSafely).not.toHaveBeenCalled();
});
