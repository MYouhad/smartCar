jest.mock('../src/repositories/live-trip-location.repository', () => ({
  terminate: jest.fn(),
}));

const repository = require('../src/repositories/live-trip-location.repository');
const {
  setLiveTripLocationSocketServer,
  notifyTripEndedSafely,
} = require('../src/modules/live-trip-location/live-trip-location.cleanup');

afterEach(() => {
  jest.clearAllMocks();
  jest.restoreAllMocks();
  setLiveTripLocationSocketServer(undefined);
});

test('logs a post-commit room notification failure without changing committed cleanup state', async () => {
  const emit = jest.fn();
  const socketsLeave = jest.fn().mockRejectedValue(new Error('socket adapter unavailable'));
  const io = { to: () => ({ emit }), in: () => ({ socketsLeave }) };
  setLiveTripLocationSocketServer(io);
  const error = jest.spyOn(console, 'error').mockImplementation(() => {});
  repository.terminate.mockResolvedValue(1);

  // Model the already committed database work, then exercise only the isolated
  // post-commit notification boundary.
  await expect(repository.terminate('trip-1')).resolves.toBe(1);
  await expect(notifyTripEndedSafely('trip-1')).resolves.toBeUndefined();

  expect(repository.terminate).toHaveBeenCalledWith('trip-1');
  expect(emit).toHaveBeenCalledWith('trip:location:ended', { tripId: 'trip-1' });
  expect(socketsLeave).toHaveBeenCalled();
  expect(error).toHaveBeenCalledWith(
    expect.stringContaining('Post-commit live-location notification failed'),
    expect.objectContaining({ message: 'socket adapter unavailable' }),
  );
});

test('attempts room eviction even when emitting the termination event throws', async () => {
  const emit = jest.fn(() => { throw new Error('broadcast failed'); });
  const socketsLeave = jest.fn().mockResolvedValue(undefined);
  const io = { to: () => ({ emit }), in: () => ({ socketsLeave }) };
  setLiveTripLocationSocketServer(io);
  const error = jest.spyOn(console, 'error').mockImplementation(() => {});

  await expect(notifyTripEndedSafely('trip-2')).resolves.toBeUndefined();

  expect(emit).toHaveBeenCalledWith('trip:location:ended', { tripId: 'trip-2' });
  expect(socketsLeave).toHaveBeenCalledWith('trip:live:trip-2');
  expect(error).toHaveBeenCalledWith(
    expect.stringContaining('Post-commit live-location notification failed'),
    expect.objectContaining({ message: 'broadcast failed' }),
  );
});
