module.exports = {
  async up(queryInterface) {
    return queryInterface.sequelize.query(`
      CREATE TABLE conversations (
        id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
        booking_id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
        created_at DATETIME(3) NOT NULL,
        updated_at DATETIME(3) NOT NULL,
        PRIMARY KEY (id),
        UNIQUE KEY conversations_booking_unique (booking_id),
        CONSTRAINT conversations_booking_fk FOREIGN KEY (booking_id)
          REFERENCES bookings (id) ON DELETE RESTRICT ON UPDATE RESTRICT
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    `);
  },

  async down(queryInterface) {
    return queryInterface.dropTable('conversations');
  },
};
