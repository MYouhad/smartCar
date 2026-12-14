'use strict';

module.exports = {
  async up(db) {
    // This provenance key is shared by ride_requests and legacy ride_matches.
    // It cannot be a foreign key to only one of those tables. The request is
    // verified and locked before creation, and ride_requests.accepted_trip_id
    // remains the authoritative FK back to the resulting trip.
    const references = await db.getForeignKeyReferencesForTable('trips');
    for (const reference of references) {
      if (reference.columnName === 'passenger_request_id') {
        await db.removeConstraint('trips', reference.constraintName);
      }
    }
    const indexes = await db.showIndex('trips');
    if (!indexes.some(index => index.unique && index.fields.length === 1 &&
        index.fields[0].attribute === 'passenger_request_id')) {
      await db.addIndex('trips', ['passenger_request_id'], {
        name: 'one_trip_per_request', unique: true,
      });
    }
  },
};
