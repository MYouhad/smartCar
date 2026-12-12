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
