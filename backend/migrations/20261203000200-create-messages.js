module.exports = {
  async up(queryInterface) {
    return queryInterface.sequelize.query(`
      CREATE TABLE messages (
        id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
        conversation_id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
        sender_id CHAR(36) COLLATE utf8mb4_bin NOT NULL,
        text TEXT NOT NULL,
        created_at DATETIME(3) NOT NULL,
        updated_at DATETIME(3) NOT NULL,
        PRIMARY KEY (id),
        KEY messages_conversation_created_idx (conversation_id, created_at),
        CONSTRAINT messages_conversation_fk FOREIGN KEY (conversation_id)
          REFERENCES conversations (id) ON DELETE RESTRICT ON UPDATE RESTRICT,
        CONSTRAINT messages_sender_fk FOREIGN KEY (sender_id)
          REFERENCES users (id) ON DELETE RESTRICT ON UPDATE RESTRICT
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    `);
  },

  async down(queryInterface) {
    return queryInterface.dropTable('messages');
  },
};
