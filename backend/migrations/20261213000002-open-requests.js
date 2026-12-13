module.exports = {
  async up(db, t) {
    const ref = model => ({ type: t.UUID, allowNull: false, references: { model, key: 'id' } });
    // Legacy, trip-specific matching sessions have no requested_departure.
    const matches = await db.describeTable('ride_matches');
    if (!matches.requested_departure) {
      await db.addColumn('ride_matches', 'requested_departure', { type: t.DATE(3), allowNull: true });
    }
    const trips = await db.describeTable('trips');
    if (!trips.passenger_request_id) {
      await db.addColumn('trips', 'passenger_request_id', { ...ref('ride_matches'), allowNull: true });
    }
    await db.createTable('driver_offers', {
      id: { type: t.UUID, primaryKey: true },
      request_id: ref('ride_matches'), driver_id: ref('users'), vehicle_id: ref('vehicles'),
      price: { type: t.DECIMAL(12, 2), allowNull: false },
      status: { type: t.ENUM('PENDING', 'ACCEPTED', 'REJECTED'), allowNull: false },
      created_at: { type: t.DATE(3), allowNull: false },
      updated_at: { type: t.DATE(3), allowNull: false },
    });
    for (const [table, fields, name, unique] of [
      ['ride_matches', ['status', 'requested_departure'], 'open_request_departure', false],
      ['ride_matches', ['passenger_id', 'created_at'], 'passenger_request_history', false],
      ['trips', ['passenger_request_id'], 'one_trip_per_request', true],
      ['driver_offers', ['request_id', 'driver_id'], 'one_offer_per_driver', true],
    ]) {
      if (!(await db.showIndex(table)).some(index => index.name === name)) {
        await db.addIndex(table, fields, { name, unique });
      }
    }
  },
};
