const conversations = require('../migrations/20261203000100-create-conversations');
const messages = require('../migrations/20261203000200-create-messages');
const addMessageReadAt = require('../migrations/20261204000100-add-message-read-at');

function queryInterface() {
  return {
    sequelize: { query: jest.fn(async () => {}) },
    dropTable: jest.fn(async () => {}),
    addColumn: jest.fn(async () => {}),
    removeColumn: jest.fn(async () => {}),
  };
}

test('creates one conversation per booking with a restrictive booking foreign key', async () => {
  const qi = queryInterface();
  await conversations.up(qi);
  const sql = qi.sequelize.query.mock.calls[0][0];
  expect(sql).toMatch(/UNIQUE KEY conversations_booking_unique \(booking_id\)/);
  expect(sql).toMatch(/FOREIGN KEY \(booking_id\)\s+REFERENCES bookings \(id\) ON DELETE RESTRICT ON UPDATE RESTRICT/);
  expect(sql).toMatch(/id CHAR\(36\) COLLATE utf8mb4_bin/);
});

test('creates messages with restrictive conversation and user foreign keys', async () => {
  const qi = queryInterface();
  await messages.up(qi);
  const sql = qi.sequelize.query.mock.calls[0][0];
  expect(sql).toMatch(/FOREIGN KEY \(conversation_id\)\s+REFERENCES conversations \(id\) ON DELETE RESTRICT ON UPDATE RESTRICT/);
  expect(sql).toMatch(/FOREIGN KEY \(sender_id\)\s+REFERENCES users \(id\) ON DELETE RESTRICT ON UPDATE RESTRICT/);
  expect(sql).toMatch(/KEY messages_conversation_created_idx \(conversation_id, created_at\)/);
});

test('rolls back in reverse dependency order', async () => {
  const messagesQi = queryInterface();
  const conversationsQi = queryInterface();
  await messages.down(messagesQi);
  await conversations.down(conversationsQi);
  expect(messagesQi.dropTable).toHaveBeenCalledWith('messages');
  expect(conversationsQi.dropTable).toHaveBeenCalledWith('conversations');
});

test('adds and removes nullable read_at column on messages', async () => {
  const qi = queryInterface();
  await addMessageReadAt.up(qi);
  expect(qi.addColumn).toHaveBeenCalledWith(
    'messages',
    'read_at',
    expect.objectContaining({ allowNull: true }),
  );
  await addMessageReadAt.down(qi);
  expect(qi.removeColumn).toHaveBeenCalledWith('messages', 'read_at');
});
