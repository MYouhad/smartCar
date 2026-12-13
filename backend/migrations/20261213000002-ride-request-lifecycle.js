module.exports = {
  async up(db, types) {
    const tripColumns = await db.describeTable('trips');
    if (!tripColumns.passenger_request_id) {
      await db.addColumn('trips', 'passenger_request_id', {
        type: types.UUID, allowNull: true,
      });
    }
    const columns = await db.describeTable('ride_requests');
    for (const [name, definition] of Object.entries({
      creator_role: { type: types.STRING(16), allowNull: false, defaultValue: 'PASSENGER' },
      status: { type: types.STRING(16), allowNull: false, defaultValue: 'OPEN' },
      origin_latitude: { type: types.DOUBLE, allowNull: true },
      origin_longitude: { type: types.DOUBLE, allowNull: true },
      destination_latitude: { type: types.DOUBLE, allowNull: true },
      destination_longitude: { type: types.DOUBLE, allowNull: true },
    })) {
      if (!columns[name]) await db.addColumn('ride_requests', name, definition);
    }
    const indexes = await db.showIndex('ride_requests');
    if (!indexes.some(index => index.name === 'ride_requests_status_departure')) {
      await db.addIndex('ride_requests', ['status', 'departure_at', 'id'], { name: 'ride_requests_status_departure' });
    }
    await db.sequelize.query("UPDATE ride_requests SET status = 'ACCEPTED' WHERE accepted_trip_id IS NOT NULL AND status = 'OPEN'");
    await db.sequelize.query('UPDATE trips t JOIN ride_requests r ON r.accepted_trip_id = t.id SET t.passenger_request_id = r.id WHERE t.passenger_request_id IS NULL');
  },
};
