jest.mock('../src/models/notification', () => ({
  findAll: jest.fn(),
  count: jest.fn(),
  findOne: jest.fn(),
}));
jest.mock('../src/models/device-token', () => ({
  findOrCreate: jest.fn(),
  findOne: jest.fn(),
  destroy: jest.fn(),
}));
jest.mock('../src/repositories/driver-owner', () => ({
  findOwnerId: jest.fn(async (uid) => uid === 'known-user' ? 'db-user-1' : null),
}));

const Notification = require('../src/models/notification');
const DeviceToken = require('../src/models/device-token');
const repository = require('../src/repositories/notifications/notifications.repository');

beforeEach(() => jest.clearAllMocks());

test('registers separate tokens for devices and returns no record for unknown Firebase users', async () => {
  DeviceToken.findOrCreate.mockResolvedValue([{ id: 'device-1', userId: 'db-user-1', platform: 'ios' }, true]);
  expect(await repository.registerToken('known-user', 'fcm-1', 'ios'))
    .toEqual({ id: 'device-1', platform: 'ios' });
  expect(DeviceToken.findOrCreate).toHaveBeenCalledWith(expect.objectContaining({
    where: { token: 'fcm-1' },
    defaults: { userId: 'db-user-1', token: 'fcm-1', platform: 'ios' },
  }));
  expect(await repository.registerToken('unknown-user', 'fcm-2')).toBeNull();
  expect(DeviceToken.findOrCreate).toHaveBeenCalledTimes(1);
});

test('unregisters only the token owned by the authenticated user', async () => {
  DeviceToken.findOne.mockResolvedValue(null);
  expect(await repository.unregisterToken('known-user', 'someone-elses-token')).toBe(false);
  expect(DeviceToken.findOne).toHaveBeenCalledWith({
    where: { token: 'someone-elses-token', userId: 'db-user-1' },
  });
  const destroy = jest.fn();
  DeviceToken.findOne.mockResolvedValue({ destroy });
  expect(await repository.unregisterToken('known-user', 'own-token')).toBe(true);
  expect(destroy).toHaveBeenCalledTimes(1);
});

test('lists and marks read only notifications owned by the mapped user', async () => {
  const row = { id: 'n1', title: 'Trip', body: 'Updated', data: {}, readAt: null, createdAt: new Date(0), update: jest.fn(async function (values) { this.readAt = values.readAt; }) };
  Notification.findAll.mockResolvedValue([row]);
  Notification.count.mockResolvedValue(1);
  expect(await repository.list('known-user')).toMatchObject({
    notifications: [{ id: 'n1', title: 'Trip' }],
    unreadCount: 1,
    hasMore: false,
    nextCursor: null,
  });
  expect(Notification.findAll).toHaveBeenCalledWith(expect.objectContaining({
    where: { userId: 'db-user-1' },
    limit: 21,
    order: [['createdAt', 'DESC'], ['id', 'DESC']],
  }));
  expect(Notification.count).toHaveBeenCalledWith({
    where: { userId: 'db-user-1', readAt: null },
  });
  Notification.findOne.mockResolvedValue(row);
  expect(await repository.markRead('known-user', 'n1')).toMatchObject({ id: 'n1' });
  expect(Notification.findOne).toHaveBeenCalledWith({ where: { id: 'n1', userId: 'db-user-1' } });
  expect(row.update).toHaveBeenCalledTimes(1);
  expect(await repository.list('unknown-user')).toBeNull();
});

test('normalizes MariaDB JSON text into the notification payload object', async () => {
  Notification.findAll.mockResolvedValue([{
    id: 'n-json', title: 'New message', body: 'hello',
    data: '{"conversationId":"conversation-1","messageId":"message-1"}',
    readAt: null, createdAt: new Date(0),
  }]);
  Notification.count.mockResolvedValue(1);

  const page = await repository.list('known-user');

  expect(page.notifications[0].data).toEqual({
    conversationId: 'conversation-1',
    messageId: 'message-1',
  });
});

const notificationIds = [
  '00000000-0000-4000-8000-000000000001',
  '00000000-0000-4000-8000-000000000002',
  '00000000-0000-4000-8000-000000000003',
];

function notification(id, createdAt, readAt = null) {
  return {
    id,
    title: `Notification ${id.slice(-1)}`,
    body: 'Trip update',
    data: {},
    readAt,
    createdAt,
  };
}

test('paginates with stable createdAt and id ordering across page boundaries', async () => {
  const tiedAt = new Date('2026-12-07T10:00:00.000Z');
  const olderAt = new Date('2026-12-07T09:00:00.000Z');
  Notification.findAll
    .mockResolvedValueOnce([
      notification(notificationIds[2], tiedAt),
      notification(notificationIds[1], tiedAt),
      notification(notificationIds[0], olderAt),
    ])
    .mockResolvedValueOnce([notification(notificationIds[0], olderAt)]);
  Notification.count.mockResolvedValue(7);

  const first = await repository.list('known-user', { limit: 2 });
  const second = await repository.list('known-user', {
    limit: 2,
    cursor: first.nextCursor,
  });

  expect(first.notifications.map(({ id }) => id)).toEqual([
    notificationIds[2], notificationIds[1],
  ]);
  expect(first).toMatchObject({ unreadCount: 7, hasMore: true });
  expect(repository.decodeCursor(first.nextCursor)).toEqual({
    createdAt: tiedAt,
    id: notificationIds[1],
  });
  expect(second.notifications.map(({ id }) => id)).toEqual([notificationIds[0]]);
  expect(second).toMatchObject({ unreadCount: 7, hasMore: false, nextCursor: null });

  expect(Notification.findAll.mock.calls[0][0]).toMatchObject({
    where: { userId: 'db-user-1' },
    limit: 3,
    order: [['createdAt', 'DESC'], ['id', 'DESC']],
  });
  expect(Notification.findAll.mock.calls[1][0].where).toEqual({
    userId: 'db-user-1',
    [require('sequelize').Op.or]: [
      { createdAt: { [require('sequelize').Op.lt]: tiedAt } },
      { createdAt: tiedAt, id: { [require('sequelize').Op.lt]: notificationIds[1] } },
    ],
  });
  expect(Notification.count).toHaveBeenCalledTimes(2);
  expect(Notification.count).toHaveBeenNthCalledWith(2, {
    where: { userId: 'db-user-1', readAt: null },
  });
});

test.each([
  ['empty inbox', []],
  ['exactly one full final page', [
    notification(notificationIds[1], new Date('2026-12-07T10:00:00.000Z')),
    notification(notificationIds[0], new Date('2026-12-07T09:00:00.000Z')),
  ]],
])('%s has no next cursor', async (_description, rows) => {
  Notification.findAll.mockResolvedValue(rows);
  Notification.count.mockResolvedValue(0);

  const page = await repository.list('known-user', { limit: 2 });

  expect(page).toMatchObject({
    notifications: rows.map(({ id }) => expect.objectContaining({ id })),
    unreadCount: 0,
    hasMore: false,
    nextCursor: null,
  });
});

test.each([0, 51, 1.5, 'not-a-number'])('rejects invalid page size %s', async (limit) => {
  await expect(repository.list('known-user', { limit })).rejects.toMatchObject({
    statusCode: 400,
  });
  expect(Notification.findAll).not.toHaveBeenCalled();
  expect(Notification.count).not.toHaveBeenCalled();
});

test('rejects malformed cursors and does not query notifications', async () => {
  await expect(repository.list('known-user', { cursor: 'not-a-cursor' }))
    .rejects.toMatchObject({ statusCode: 400 });
  expect(Notification.findAll).not.toHaveBeenCalled();
  expect(Notification.count).not.toHaveBeenCalled();
});

test('unread summary is user scoped and falls after marking a notification read', async () => {
  const row = {
    ...notification(notificationIds[0], new Date('2026-12-07T10:00:00.000Z')),
    update: jest.fn(async function (values) { this.readAt = values.readAt; }),
  };
  Notification.findOne.mockResolvedValue(row);
  Notification.findAll.mockResolvedValue([row]);
  Notification.count.mockResolvedValueOnce(5).mockResolvedValueOnce(4);

  const before = await repository.list('known-user', { limit: 1 });
  await repository.markRead('known-user', row.id);
  const after = await repository.list('known-user', { limit: 1 });

  expect(before.unreadCount).toBe(5);
  expect(after.unreadCount).toBe(4);
  expect(Notification.count).toHaveBeenNthCalledWith(1, {
    where: { userId: 'db-user-1', readAt: null },
  });
  expect(Notification.count).toHaveBeenNthCalledWith(2, {
    where: { userId: 'db-user-1', readAt: null },
  });
});
