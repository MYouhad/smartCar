const routing = require('../src/services/routing/routing.service');

const osrmResponse = (overrides = {}) => ({
  ok: true,
  json: async () => ({
    code: 'Ok',
    routes: [{
      distance: 12500,
      duration: 1440,
      geometry: { type: 'LineString', coordinates: [[-7.58, 33.57], [-7.6, 33.58]] },
      ...overrides,
    }],
  }),
});

beforeEach(() => { routing.clearCache(); });

test('requests OSRM in longitude,latitude order and normalizes road distance, ETA and GeoJSON geometry', async () => {
  const fetch = jest.fn(async () => osrmResponse());
  const route = await routing.directions({ startLat: 33.57, startLng: -7.58, endLat: 33.58, endLng: -7.6 }, { fetch, baseUrl: 'https://osrm.test' });
  const [url] = fetch.mock.calls[0];
  expect(url.pathname).toBe('/route/v1/driving/-7.58,33.57;-7.6,33.58');
  expect(url.searchParams.get('geometries')).toBe('geojson');
  expect(route).toEqual({
    distanceMeters: 12500,
    distanceKm: 12.5,
    durationSeconds: 1440,
    durationMinutes: 24,
    geometry: { type: 'LineString', coordinates: [[-7.58, 33.57], [-7.6, 33.58]] },
  });
});

test('caches identical route requests briefly', async () => {
  const fetch = jest.fn(async () => osrmResponse());
  const query = { startLat: 33.57, startLng: -7.58, endLat: 33.58, endLng: -7.6 };
  await routing.directions(query, { fetch, baseUrl: 'https://osrm.test' });
  await routing.directions(query, { fetch, baseUrl: 'https://osrm.test' });
  expect(fetch).toHaveBeenCalledTimes(1);
});

test('rejects invalid coordinates without calling OSRM', async () => {
  const fetch = jest.fn();
  await expect(routing.directions({ startLat: 91, startLng: 0, endLat: 0, endLng: 0 }, { fetch })).rejects.toMatchObject({ statusCode: 400 });
  expect(fetch).not.toHaveBeenCalled();
});

test('reports no route and unavailable service without inventing a route', async () => {
  await expect(routing.directions({ startLat: 1, startLng: 1, endLat: 2, endLng: 2 }, {
    fetch: async () => ({ ok: true, json: async () => ({ code: 'NoRoute', routes: [] }) }),
    baseUrl: 'https://osrm.test',
  })).rejects.toMatchObject({ statusCode: 404 });
  await expect(routing.directions({ startLat: 3, startLng: 3, endLat: 4, endLng: 4 }, {
    fetch: async () => { throw new Error('network unavailable'); },
    baseUrl: 'https://osrm.test',
  })).rejects.toMatchObject({ statusCode: 503 });
});


test.each(['timeout', 'server'])('retries a temporary %s failure and caches the recovered route', async (failure) => {
  const fetch = jest.fn().mockImplementationOnce(async () => {
    if (failure === 'timeout') throw new DOMException('Timed out', 'TimeoutError');
    return { ok: false, status: 503 };
  }).mockResolvedValue(osrmResponse());
  const query = { startLat: 30.4, startLng: -9.6, endLat: 30.45, endLng: -9.65 };
  const result = await routing.directions(query, { fetch, baseUrl: 'https://osrm.test' });
  expect(result.distanceMeters).toBe(12500);
  expect(fetch).toHaveBeenCalledTimes(2);
  expect(fetch.mock.calls[0][1].signal).not.toBe(fetch.mock.calls[1][1].signal);
  await routing.directions(query, { fetch, baseUrl: 'https://osrm.test' });
  expect(fetch).toHaveBeenCalledTimes(2);
});

test('bounds retries and exposes an actionable provider failure without caching it', async () => {
  const fetch = jest.fn(async () => { throw new Error('offline'); });
  const query = { startLat: 30.4, startLng: -9.6, endLat: 30.45, endLng: -9.65 };
  await expect(routing.directions(query, { fetch, baseUrl: 'https://osrm.test' })).rejects.toMatchObject({
    statusCode: 503, publicMessage: 'Route calculation is temporarily unavailable. Please try again.',
  });
  expect(fetch).toHaveBeenCalledTimes(2);
  fetch.mockResolvedValue(osrmResponse());
  expect((await routing.directions(query, { fetch, baseUrl: 'https://osrm.test' })).distanceMeters).toBe(12500);
});

test('does not retry a provider client error or a valid no-route response', async () => {
  const query = { startLat: 30.4, startLng: -9.6, endLat: 30.45, endLng: -9.65 };
  const clientError = jest.fn(async () => ({ ok: false, status: 400 }));
  await expect(routing.directions(query, { fetch: clientError, baseUrl: 'https://osrm.test' })).rejects.toMatchObject({ statusCode: 503 });
  expect(clientError).toHaveBeenCalledTimes(1);
  const noRoute = jest.fn(async () => ({ ok: true, json: async () => ({ code: 'NoRoute' }) }));
  await expect(routing.directions(query, { fetch: noRoute, baseUrl: 'https://osrm.test' })).rejects.toMatchObject({ statusCode: 404, publicMessage: 'No drivable route was found' });
  expect(noRoute).toHaveBeenCalledTimes(1);
});
