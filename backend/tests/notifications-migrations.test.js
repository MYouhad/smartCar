const notifications = require('../migrations/20261203000300-create-notifications');
const deviceTokens = require('../migrations/20261203000400-create-device-tokens');

function makeQueryInterface() {
  return {
    sequelize: { query: jest.fn(async () => {}) },
    dropTable: jest.fn(async () => {}),
  };
}

test('creates persistent user-owned notifications with a user/time index', async () => {
  const qi = makeQueryInterface();
  await notifications.up(qi);
  const sql = qi.sequelize.query.mock.calls[0][0];
  expect(sql).toMatch(/FOREIGN KEY \(user_id\)\s+REFERENCES users \(id\) ON DELETE RESTRICT ON UPDATE RESTRICT/);
  expect(sql).toMatch(/notifications_user_created_idx \(user_id, created_at\)/);
  expect(sql).toMatch(/read_at DATETIME\(3\) NULL/);
});

test('supports many device tokens per user and enforces token uniqueness', async () => {
  const qi = makeQueryInterface();
  await deviceTokens.up(qi);
  const sql = qi.sequelize.query.mock.calls[0][0];
  expect(sql).toMatch(/UNIQUE KEY device_tokens_token_unique \(token\)/);
  expect(sql).toMatch(/KEY device_tokens_user_idx \(user_id\)/);
  expect(sql).toMatch(/FOREIGN KEY \(user_id\)\s+REFERENCES users \(id\) ON DELETE CASCADE ON UPDATE RESTRICT/);
});

test('supports rollback of each table', async () => {
  const notificationQi = makeQueryInterface();
  const tokenQi = makeQueryInterface();
  await deviceTokens.down(tokenQi);
  await notifications.down(notificationQi);
  expect(tokenQi.dropTable).toHaveBeenCalledWith('device_tokens');
  expect(notificationQi.dropTable).toHaveBeenCalledWith('notifications');
});
