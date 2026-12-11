const estimate = require('../src/services/reservations/route-estimate');
const from = { latitude: 30, longitude: -9 };
const to = { latitude: 31, longitude: -8 };
const original = global.fetch;
afterEach(() => { global.fetch = original; });
test('no public routing fallback for passenger pins', async () => {
  global.fetch = jest.fn();
  expect(await estimate(from, to, '')).toBeNull();
  expect(global.fetch).not.toHaveBeenCalled();
});
test('route estimates require valid service output', async () => {
  const points = [[-9, 30], [-8, 31]];
  global.fetch = jest.fn().mockResolvedValue({
    ok: true, json: async () => ({ routes: [{ duration: 87, distance: 320, geometry: { coordinates: points } }] }),
  });
  expect(await estimate(from, to, 'https://router.invalid')).toEqual({ meters: 320, seconds: 87, points });
  expect(global.fetch.mock.calls[0][0].pathname).toBe('/route/v1/driving/-9,30;-8,31');
  global.fetch.mockRejectedValueOnce(new Error('unavailable'));
  expect(await estimate(from, to, 'https://router.invalid')).toBeNull();
});
