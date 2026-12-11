'use strict';

const bookingMigration = require('../migrations/20261210000001-add-booking-rejected-state');
const reviewMigration = require('../migrations/20261210000002-create-reviews');

const legacyStatus = "ENUM('PENDING','CONFIRMED','CANCELLED','COMPLETED')";
const currentStatus = "ENUM('PENDING','CONFIRMED','CANCELLED','REJECTED','COMPLETED')";

function queryInterface({ rejectionReason = null, status = legacyStatus } = {}) {
  return {
    describeTable: jest.fn(async () => ({
      status: { type: status },
      ...(rejectionReason ? { rejection_reason: { type: rejectionReason } } : {}),
    })),
    addColumn: jest.fn(async () => {}),
    changeColumn: jest.fn(async () => {}),
  };
}

test('booking migration adds the rejection field and supported status to the legacy schema', async () => {
  const qi = queryInterface();

  await bookingMigration.up(qi, {
    TEXT: 'TEXT',
    ENUM: (...values) => ({ values }),
  });

  expect(qi.addColumn).toHaveBeenCalledWith('bookings', 'rejection_reason', {
    type: 'TEXT',
    allowNull: true,
  });
  expect(qi.changeColumn).toHaveBeenCalledWith('bookings', 'status', {
    type: { values: ['PENDING', 'CONFIRMED', 'CANCELLED', 'REJECTED', 'COMPLETED'] },
    allowNull: false,
    defaultValue: 'PENDING',
  });
});

test('booking migration safely accepts the already-applied canonical schema on retry', async () => {
  const qi = queryInterface({ rejectionReason: 'TEXT', status: currentStatus });

  await bookingMigration.up(qi, { TEXT: 'TEXT', ENUM: jest.fn() });

  expect(qi.addColumn).not.toHaveBeenCalled();
  expect(qi.changeColumn).not.toHaveBeenCalled();
});

test('booking migration refuses an unexpected existing status enum', async () => {
  const qi = queryInterface({ status: "ENUM('PENDING','CONFIRMED','CANCELLED','ARCHIVED')" });

  await expect(bookingMigration.up(qi, { TEXT: 'TEXT', ENUM: jest.fn() }))
    .rejects.toThrow(/unexpected/);
  expect(qi.changeColumn).not.toHaveBeenCalled();
});

function reviewQueryInterface({ exists = false, missingColumn = null } = {}) {
  const columns = Object.fromEntries([
    'id', 'trip_id', 'reviewer_id', 'reviewee_id', 'rating', 'comment', 'created_at', 'updated_at',
  ].filter((column) => column !== missingColumn).map((column) => [column, { type: 'VARCHAR(36)' }]));
  const foreignKeys = [
    { columnName: 'trip_id', referencedTableName: 'trips', referencedColumnName: 'id' },
    { columnName: 'reviewer_id', referencedTableName: 'users', referencedColumnName: 'id' },
    { columnName: 'reviewee_id', referencedTableName: 'users', referencedColumnName: 'id' },
  ];
  let indexes = [{ name: 'PRIMARY', unique: true, fields: [{ attribute: 'id' }] }];
  return {
    tableExists: jest.fn(async () => exists),
    createTable: jest.fn(async () => {}),
    describeTable: jest.fn(async () => columns),
    showIndex: jest.fn(async () => indexes),
    addIndex: jest.fn(async (_table, fields, options) => {
      indexes.push({ name: options.name, unique: Boolean(options.unique), fields: fields.map((attribute) => ({ attribute })) });
    }),
    getForeignKeyReferencesForTable: jest.fn(async () => foreignKeys),
    addConstraint: jest.fn(async () => {}),
  };
}

test('review migration creates a fresh table and all required indexes', async () => {
  const qi = reviewQueryInterface();

  await reviewMigration.up(qi, { UUID: 'UUID', UUIDV4: 'UUIDV4', TEXT: 'TEXT', INTEGER: 'INTEGER', DATE: () => 'DATE' });

  expect(qi.createTable).toHaveBeenCalledWith('reviews', expect.any(Object));
  expect(qi.addIndex).toHaveBeenCalledTimes(3);
  expect(qi.addConstraint).not.toHaveBeenCalled();
});

test('review migration repairs missing indexes on an existing schema without recreating its table', async () => {
  const qi = reviewQueryInterface({ exists: true });

  await reviewMigration.up(qi, {});

  expect(qi.createTable).not.toHaveBeenCalled();
  expect(qi.addIndex).toHaveBeenCalledTimes(3);
  expect(qi.addConstraint).not.toHaveBeenCalled();
});

test('review migration refuses to mark an incomplete existing table as applied', async () => {
  const qi = reviewQueryInterface({ exists: true, missingColumn: 'reviewee_id' });

  await expect(reviewMigration.up(qi, {})).rejects.toThrow(/incomplete/);
  expect(qi.addIndex).not.toHaveBeenCalled();
});
