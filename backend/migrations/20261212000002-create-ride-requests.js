module.exports = {
  up: ({ sequelize }) => sequelize.query(`
    CREATE TABLE IF NOT EXISTS ride_requests (
      id CHAR(36) COLLATE utf8mb4_bin NOT NULL PRIMARY KEY,
      passenger_id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
      origin VARCHAR(255) NOT NULL,
      destination VARCHAR(255) NOT NULL,
      departure_at DATETIME(3) NOT NULL,
      seats INT UNSIGNED NOT NULL,
      contribution_dh DECIMAL(8,2) NOT NULL,
      accepted_trip_id CHAR(36) COLLATE utf8mb4_bin NULL UNIQUE,
      INDEX ride_requests_open (accepted_trip_id, departure_at, id),
      FOREIGN KEY (passenger_id) REFERENCES users(id) ON DELETE RESTRICT,
      FOREIGN KEY (accepted_trip_id) REFERENCES trips(id) ON DELETE RESTRICT
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  `),
};
