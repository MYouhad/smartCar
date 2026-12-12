const { DataTypes } = require('sequelize');

module.exports = {
  async up(db, types) {
    const vehicleColumns = await db.describeTable('vehicles');
    if (!vehicleColumns.vehicle_type) {
      await db.addColumn('vehicles', 'vehicle_type', {
        type: types.ENUM('CAR', 'MOTORCYCLE'), allowNull: true,
      });
    }
    if (!vehicleColumns.fuel_type) {
      await db.addColumn('vehicles', 'fuel_type', {
        type: types.ENUM('DIESEL', 'ESSENCE'), allowNull: true,
      });
    }

    const tripColumns = await db.describeTable('trips');
    const fields = {
      origin_latitude: types.DOUBLE,
      origin_longitude: types.DOUBLE,
      destination_latitude: types.DOUBLE,
      destination_longitude: types.DOUBLE,
      route_distance_km: types.DECIMAL(10, 2),
      vehicle_category: types.ENUM('CAR', 'MOTORCYCLE'),
      fuel_type: types.ENUM('DIESEL', 'ESSENCE'),
      fuel_price_dh: types.DECIMAL(6, 2),
      fuel_consumption_l_per_100_km: types.DECIMAL(6, 2),
      estimated_total_cost_dh: types.DECIMAL(10, 2),
      confirmed_passenger_count: types.INTEGER.UNSIGNED,
      total_occupants: types.INTEGER.UNSIGNED,
      pricing_finalized_at: types.DATE(3),
    };
    for (const [name, type] of Object.entries(fields)) {
      if (!tripColumns[name]) {
        await db.addColumn('trips', name, {
          type,
          allowNull: !['confirmed_passenger_count', 'total_occupants'].includes(name),
          ...(name === 'confirmed_passenger_count' ? { defaultValue: 0 } : {}),
          ...(name === 'total_occupants' ? { defaultValue: 1 } : {}),
        });
      }
    }
    const [contributionChecks] = await db.sequelize.query(`
      SELECT CONSTRAINT_NAME
      FROM information_schema.TABLE_CONSTRAINTS
      WHERE CONSTRAINT_SCHEMA = DATABASE()
        AND TABLE_NAME = 'trips'
        AND CONSTRAINT_NAME = 'trips_contribution_check'
        AND CONSTRAINT_TYPE = 'CHECK'
    `);
    if (contributionChecks.length) {
      // The legacy 0–40 check conflicts with real fuel-cost estimates for
      // longer trips and must not cap the new server-calculated contribution.
      await db.sequelize.query('ALTER TABLE trips DROP CHECK trips_contribution_check');
    }
    await db.changeColumn('trips', 'contribution_dh', {
      type: types.DECIMAL(10, 2), allowNull: true,
    });

    await db.sequelize.query(`
      CREATE TABLE IF NOT EXISTS trip_pricing_adjustments (
        id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
        trip_id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
        reason ENUM('PUBLISHED', 'TRIP_UPDATED', 'PASSENGER_JOINED', 'PASSENGER_CANCELLED') NOT NULL,
        previous_contribution_dh DECIMAL(10, 2) NULL,
        contribution_dh DECIMAL(10, 2) NOT NULL,
        confirmed_passenger_count INT UNSIGNED NOT NULL,
        total_occupants INT UNSIGNED NOT NULL,
        estimated_total_cost_dh DECIMAL(10, 2) NOT NULL,
        created_at DATETIME(3) NOT NULL,
        PRIMARY KEY (id),
        KEY trip_pricing_adjustments_trip_created_idx (trip_id, created_at),
        CONSTRAINT trip_pricing_adjustments_trip_fk FOREIGN KEY (trip_id)
          REFERENCES trips (id) ON DELETE RESTRICT ON UPDATE RESTRICT
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    `);
  },

  async down(db) {
    await db.sequelize.query('DROP TABLE IF EXISTS trip_pricing_adjustments');
    for (const name of [
      'pricing_finalized_at', 'total_occupants', 'confirmed_passenger_count',
      'estimated_total_cost_dh', 'fuel_consumption_l_per_100_km', 'fuel_price_dh',
      'fuel_type', 'vehicle_category', 'route_distance_km', 'destination_longitude',
      'destination_latitude', 'origin_longitude', 'origin_latitude',
    ]) {
      const columns = await db.describeTable('trips');
      if (columns[name]) await db.removeColumn('trips', name);
    }
    await db.changeColumn('trips', 'contribution_dh', {
      type: DataTypes.INTEGER.UNSIGNED, allowNull: true,
    });
    for (const name of ['fuel_type', 'vehicle_type']) {
      const columns = await db.describeTable('vehicles');
      if (columns[name]) await db.removeColumn('vehicles', name);
    }
  },
};
