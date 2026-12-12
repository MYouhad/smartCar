const routing = require('../src/services/routing/routing.service');
const estimate = require('../src/services/reservations/route-estimate');

const from = { latitude: 30, longitude: -9 };
const to = { latitude: 31, longitude: -8 };
const route = {
  durationSeconds: 87,
  distanceMeters: 320,
  geometry: { coordinates: [[-9, 30], [-8, 31]] },
};

beforeEach(() => {
  estimate.clearCache();
  jest.restoreAllMocks();
});

test('uses OSRM road distance, duration, and geometry', async () => {
  jest.spyOn(routing, 'directions').mockResolvedValue(route);
  await expect(estimate(from, to)).resolves.toEqual({
    meters: 320,
    seconds: 87,
    points: [[-9, 30], [-8, 31]],
  });
  expect(routing.directions).toHaveBeenCalledWith({
    startLat: 30,
    startLng: -9,
    endLat: 31,
    endLng: -8,
  });
});

test('avoids repeat requests for small GPS changes and recalculates after meaningful movement', async () => {
  const directions = jest.spyOn(routing, 'directions').mockResolvedValue(route);
  await estimate(from, to);
  await estimate({ latitude: 30.0002, longitude: -9 }, to);
  expect(directions).toHaveBeenCalledTimes(1);
  await estimate({ latitude: 30.002, longitude: -9 }, to);
  expect(directions).toHaveBeenCalledTimes(2);
});

test('returns null when OSRM is unavailable', async () => {
  jest.spyOn(routing, 'directions').mockRejectedValue(new Error('unavailable'));
  await expect(estimate(from, to)).resolves.toBeNull();
});
