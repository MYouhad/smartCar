module.exports = {
  async up(db, types) {
    const columns = await db.describeTable('ride_requests');
    const fields = {
      origin_address: { type: types.STRING(500), allowNull: true },
      destination_address: { type: types.STRING(500), allowNull: true },
      notes: { type: types.TEXT, allowNull: true },
      route_distance_km: { type: types.DOUBLE, allowNull: true },
      route_duration_minutes: { type: types.INTEGER.UNSIGNED, allowNull: true },
      route_geometry: { type: types.JSON, allowNull: true },
      created_at: { type: types.DATE(3), allowNull: false, defaultValue: types.literal('CURRENT_TIMESTAMP(3)') },
      accepted_at: { type: types.DATE(3), allowNull: true },
    };
    for (const [field, definition] of Object.entries(fields)) {
      if (!columns[field]) await db.addColumn('ride_requests', field, definition);
    }
    const matchColumns = await db.describeTable('ride_matches');
    if (!matchColumns.requested_departure) await db.addColumn('ride_matches', 'requested_departure', { type: types.DATE(3), allowNull: true });
    await db.sequelize.query("UPDATE ride_requests SET status = 'PENDING' WHERE status = 'OPEN'");
    await db.changeColumn('ride_requests', 'status', { type: types.STRING(16), allowNull: false, defaultValue: 'PENDING' });
  },
};
