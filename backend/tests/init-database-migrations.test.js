'use strict';

const { syncLegacyBookingTable } = require('../src/config/init-database');

test('legacy booking initialization leaves Dev4 rejection schema to versioned migrations', async () => {
  const attributes = {
    id: { type: 'UUID', primaryKey: true },
    status: { type: 'ENUM', values: ['PENDING', 'CONFIRMED', 'CANCELLED', 'REJECTED', 'COMPLETED'] },
    rejectionReason: { type: 'TEXT', field: 'rejection_reason' },
  };
  const bookingModel = { getAttributes: () => attributes };
  const legacyModel = { sync: jest.fn().mockResolvedValue(undefined) };
  const database = {
    models: {},
    define: jest.fn((_name, definedAttributes, options) => {
      legacyModel.attributes = definedAttributes;
      legacyModel.options = options;
      return legacyModel;
    }),
  };

  await syncLegacyBookingTable(bookingModel, database);

  expect(database.define).toHaveBeenCalledWith(
    'LegacyBookingSchema',
    expect.any(Object),
    { tableName: 'bookings', underscored: true, timestamps: false },
  );
  expect(legacyModel.attributes).not.toHaveProperty('rejectionReason');
  expect(legacyModel.attributes.status.type.values).toEqual([
    'PENDING', 'CONFIRMED', 'CANCELLED', 'COMPLETED',
  ]);
  expect(legacyModel.sync).toHaveBeenCalledTimes(1);
});
