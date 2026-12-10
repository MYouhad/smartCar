module.exports = {
  async up(queryInterface) {
    return queryInterface.sequelize.query(`
      CREATE TABLE live_trip_locations (
        trip_id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
        latitude DOUBLE NOT NULL,
        longitude DOUBLE NOT NULL,
        updated_at DATETIME(3) NOT NULL,
        PRIMARY KEY (trip_id),
        CONSTRAINT live_trip_locations_trip_fk FOREIGN KEY (trip_id)
          REFERENCES trips (id) ON DELETE CASCADE ON UPDATE RESTRICT,
        CONSTRAINT live_trip_locations_latitude_check CHECK (latitude BETWEEN -90 AND 90),
        CONSTRAINT live_trip_locations_longitude_check CHECK (longitude BETWEEN -180 AND 180)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    `);
  },

  async down(queryInterface) {
    return queryInterface.dropTable('live_trip_locations');
  },
};
