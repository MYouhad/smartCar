const { routeCompatibility } = require('../src/services/trips/proximity');

const trip = {
  origin: 'Agadir',
  destination: 'Ait Melloul',
  originLatitude: 30,
  originLongitude: -9,
  destinationLatitude: 30.1,
  destinationLongitude: -9,
};

test('matches pickups and destinations passing near a driver route in travel order', () => {
  const result = routeCompatibility(
    { latitude: 30.01, longitude: -9 },
    { latitude: 30.08, longitude: -9.005 },
    trip,
  );

  expect(result).toMatchObject({ destinationMatch: 'route' });
  expect(result.pickupDistanceKm).toBeLessThan(5);
  expect(result.destinationDistanceKm).toBeLessThan(5);
});

test('rejects journeys whose pickup and destination run against the driver route', () => {
  expect(routeCompatibility(
    { latitude: 30.09, longitude: -9 },
    { latitude: 30.02, longitude: -9 },
    trip,
  )).toBeNull();
});

test('rejects pickups and destinations outside the configured route tolerances', () => {
  expect(routeCompatibility(
    { latitude: 31, longitude: -9 },
    { latitude: 31, longitude: -9.1 },
    trip,
  )).toBeNull();
});

test('uses an environment-configured route deviation threshold', () => {
  const original = process.env.SMARTCAR_MATCH_ROUTE_DEVIATION_KM;
  process.env.SMARTCAR_MATCH_ROUTE_DEVIATION_KM = '0.1';
  try {
    jest.isolateModules(() => {
      const { routeCompatibility: withStrictRoute } =
        require('../src/services/trips/proximity');
      expect(withStrictRoute(
        { latitude: 30.01, longitude: -9 },
        { latitude: 30.08, longitude: -9.005 },
        trip,
      )).toBeNull();
    });
  } finally {
    if (original === undefined) delete process.env.SMARTCAR_MATCH_ROUTE_DEVIATION_KM;
    else process.env.SMARTCAR_MATCH_ROUTE_DEVIATION_KM = original;
  }
});
