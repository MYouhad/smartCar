module.exports = {
  async up(db, types) {
    const columns = await db.describeTable('bookings');
    const fields = {
      offered_price: types.INTEGER.UNSIGNED,
      driver_price: types.INTEGER.UNSIGNED,
      accepted_price: types.INTEGER.UNSIGNED,
      request_group: types.UUID,
      pickup_latitude: types.DOUBLE,
      pickup_longitude: types.DOUBLE,
      pickup_address: types.STRING(500),
      destination_latitude: types.DOUBLE,
      destination_longitude: types.DOUBLE,
      destination_address: types.STRING(500),
      passenger_report: types.TEXT,
      started_at: types.DATE(3),
      completed_at: types.DATE(3),
      arrived_at: types.DATE(3),
    };
    for (const [name, type] of Object.entries(fields)) {
      if (!columns[name]) await db.addColumn('bookings', name, { type, allowNull: true });
    }
  },
};
