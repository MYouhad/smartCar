const Trip = require('../src/models/trip');

test('trip searches read fuel consumption from the automatic pricing migration column', () => {
  expect(Trip.getAttributes().fuelConsumptionLPer100Km.field)
    .toBe('fuel_consumption_l_per_100_km');
});
