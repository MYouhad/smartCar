const { DataTypes } = require('sequelize');
const migration = require('../migrations/20261213000004-repair-ride-request-addresses');

test('repairs the previously applied schema without touching existing columns or rows', async () => {
  const columns = { id: {}, origin: {}, destination: {} };
  const db = {
    describeTable: jest.fn(async () => ({ ...columns })),
    addColumn: jest.fn(async (_table, field, definition) => { columns[field] = definition; }),
  };
  await migration.up(db, DataTypes);
  expect(db.addColumn.mock.calls.map(call => call[1])).toEqual(['origin_address', 'destination_address']);
  expect(columns.origin_address.allowNull).toBe(true);
  expect(columns.origin_address.type.options.length).toBe(500);
  await migration.up(db, DataTypes);
  expect(db.addColumn).toHaveBeenCalledTimes(2);
});

test('adds only the missing address field after a partial migration', async () => {
  const db = { describeTable: jest.fn(async () => ({ origin_address: {} })), addColumn: jest.fn() };
  await migration.up(db, DataTypes);
  expect(db.addColumn).toHaveBeenCalledTimes(1);
  expect(db.addColumn.mock.calls[0][1]).toBe('destination_address');
});
