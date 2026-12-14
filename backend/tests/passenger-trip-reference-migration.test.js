const migration = require('../migrations/20261213000005-repair-passenger-trip-reference');

function database(references = [], indexes = []) {
  return {
    getForeignKeyReferencesForTable: jest.fn(async () => references),
    removeConstraint: jest.fn(), showIndex: jest.fn(async () => indexes), addIndex: jest.fn(),
  };
}

test('removes the single-source request FK but preserves driver ownership and uniqueness', async () => {
  const db = database([
    { columnName: 'passenger_request_id', constraintName: 'old_match_fk' },
    { columnName: 'driver_id', constraintName: 'driver_fk' },
  ], [{ unique: true, fields: [{ attribute: 'passenger_request_id' }] }]);
  await migration.up(db);
  expect(db.removeConstraint).toHaveBeenCalledTimes(1);
  expect(db.removeConstraint).toHaveBeenCalledWith('trips', 'old_match_fk');
  expect(db.addIndex).not.toHaveBeenCalled();
});

test('adds the unique request index on installations created by model sync', async () => {
  const db = database();
  await migration.up(db);
  expect(db.addIndex).toHaveBeenCalledWith('trips', ['passenger_request_id'], { name: 'one_trip_per_request', unique: true });
});

test('an already repaired schema is unchanged', async () => {
  const db = database([], [{ unique: true, fields: [{ attribute: 'passenger_request_id' }] }]);
  await migration.up(db);
  expect(db.removeConstraint).not.toHaveBeenCalled();
  expect(db.addIndex).not.toHaveBeenCalled();
});
