module.exports = {
  async up(queryInterface) {
    return queryInterface.sequelize.query(`
      CREATE TABLE device_tokens (
        id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
        user_id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
        token VARCHAR(512) NOT NULL,
        platform VARCHAR(24) NULL,
        created_at DATETIME(3) NOT NULL,
        updated_at DATETIME(3) NOT NULL,
        PRIMARY KEY (id),
        UNIQUE KEY device_tokens_token_unique (token),
        KEY device_tokens_user_idx (user_id),
        CONSTRAINT device_tokens_user_fk FOREIGN KEY (user_id)
          REFERENCES users (id) ON DELETE CASCADE ON UPDATE RESTRICT
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    `);
  },

  async down(queryInterface) {
    return queryInterface.dropTable('device_tokens');
  },
};
