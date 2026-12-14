'use strict';

// Some installations applied the journey-details migration before its address
// fields were added. Repair those databases with a new, forward-only migration.
module.exports = {
  async up(db, types) {
    const columns = await db.describeTable('ride_requests');
    for (const field of ['origin_address', 'destination_address']) {
      if (!columns[field]) {
        await db.addColumn('ride_requests', field, {
          type: types.STRING(500), allowNull: true,
        });
      }
    }
  },
};
