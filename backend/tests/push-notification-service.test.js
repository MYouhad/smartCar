jest.mock('../src/config/firebase', () => ({
  messaging: jest.fn(),
}));
jest.mock('../src/models/notification', () => ({ create: jest.fn(), findOrCreate: jest.fn() }));
jest.mock('../src/models/device-token', () => ({
  findAll: jest.fn(),
  destroy: jest.fn(),
}));
jest.mock('../src/repositories/driver-owner', () => ({
  findOwnerId: jest.fn(async (uid) => uid === 'firebase-1' ? 'user-1' : null),
}));
jest.mock('../src/modules/notifications/notification.socket', () => ({
  emitNotification: jest.fn(),
}));

const firebase = require('../src/config/firebase');
const Notification = require('../src/models/notification');
const DeviceToken = require('../src/models/device-token');
const { emitNotification } = require('../src/modules/notifications/notification.socket');
const { createForUser, createForFirebaseUser } =
  require('../src/services/notifications/push-notification.service');

beforeEach(() => {
  jest.clearAllMocks();
  Notification.create.mockResolvedValue({ id: 'notification-1' });
  DeviceToken.findAll.mockResolvedValue([]);
  firebase.messaging.mockReturnValue({ sendEachForMulticast: jest.fn() });
});

test('persists notifications and sends push to every registered device', async () => {
  DeviceToken.findAll.mockResolvedValue([
    { id: 'd1', token: 'token-1' },
    { id: 'd2', token: 'token-2' },
  ]);
  const send = jest.fn(async () => ({
    responses: [{ success: true }, { success: true }],
  }));
  firebase.messaging.mockReturnValue({ sendEachForMulticast: send });
  const notification = await createForFirebaseUser('firebase-1', {
    title: 'Trip update',
    body: 'Your ride is confirmed',
    data: { bookingId: 'b1' },
  });
  expect(notification.id).toBe('notification-1');
  expect(Notification.create).toHaveBeenCalledWith({
    userId: 'user-1',
    title: 'Trip update',
    body: 'Your ride is confirmed',
    data: { bookingId: 'b1' },
  });
  expect(send).toHaveBeenCalledWith(expect.objectContaining({
    tokens: ['token-1', 'token-2'],
    data: expect.objectContaining({ bookingId: 'b1', notificationId: 'notification-1' }),
  }));
  expect(Notification.create.mock.invocationCallOrder[0])
    .toBeLessThan(send.mock.invocationCallOrder[0]);
  expect(Notification.create.mock.invocationCallOrder[0])
    .toBeLessThan(emitNotification.mock.invocationCallOrder[0]);
  expect(emitNotification).toHaveBeenCalledWith('user-1', expect.objectContaining({ id: 'notification-1' }));
});

test('removes only invalid FCM tokens and keeps notifications when delivery throws', async () => {
  DeviceToken.findAll.mockResolvedValue([
    { id: 'good', token: 'good-token' },
    { id: 'invalid', token: 'invalid-token' },
  ]);
  const send = jest.fn()
    .mockResolvedValueOnce({ responses: [
      { success: true },
      { success: false, error: { code: 'messaging/registration-token-not-registered' } },
    ] })
    .mockRejectedValueOnce(new Error('FCM unavailable'));
  firebase.messaging.mockReturnValue({ sendEachForMulticast: send });
  await expect(createForUser('user-1', { title: 'Title', body: 'Body' })).resolves.toMatchObject({ id: 'notification-1' });
  expect(DeviceToken.destroy).toHaveBeenCalledWith({ where: { id: ['invalid'] } });

  DeviceToken.findAll.mockResolvedValue([{ id: 'd3', token: 'token-3' }]);
  await expect(createForUser('user-1', { title: 'Title', body: 'Body' })).resolves.toMatchObject({ id: 'notification-1' });
});

test('does not create a notification for an unknown Firebase user', async () => {
  expect(await createForFirebaseUser('unknown', { title: 'x', body: 'y' })).toBeNull();
  expect(Notification.create).not.toHaveBeenCalled();
});

test('does not emit when persistence fails and isolates socket broadcast failures', async () => {
  Notification.create.mockRejectedValueOnce(new Error('database unavailable'));
  await expect(createForUser('user-1', { title: 'x', body: 'y' })).rejects.toThrow('database unavailable');
  expect(emitNotification).not.toHaveBeenCalled();

  Notification.create.mockResolvedValueOnce({ id: 'persisted', title: 'x', body: 'y' });
  emitNotification.mockImplementationOnce(() => { throw new Error('socket unavailable'); });
  await expect(createForUser('user-1', { title: 'x', body: 'y' })).resolves.toMatchObject({ id: 'persisted' });
  expect(DeviceToken.findAll).toHaveBeenCalled();
});

test('uses the per-message dedupe key and skips duplicate delivery', async () => {
  Notification.findOrCreate.mockResolvedValueOnce([{ id: 'existing' }, false]);
  const result = await createForUser('user-1', {
    title: 'New message',
    body: 'Hello',
    dedupeKey: 'message:m1',
  });
  expect(result.id).toBe('existing');
  expect(Notification.findOrCreate).toHaveBeenCalledWith(expect.objectContaining({
    where: { userId: 'user-1', dedupeKey: 'message:m1' },
  }));
  expect(emitNotification).not.toHaveBeenCalled();
  expect(DeviceToken.findAll).not.toHaveBeenCalled();
});

test('reprocessing one message persists once and attempts FCM only for the created notification', async () => {
  let persisted = false;
  Notification.findOrCreate.mockImplementation(async ({ defaults }) => {
    if (persisted) return [{ id: 'notification-once', ...defaults }, false];
    persisted = true;
    return [{ id: 'notification-once', ...defaults }, true];
  });
  DeviceToken.findAll.mockResolvedValue([{ id: 'device-1', token: 'fcm-token' }]);
  const send = jest.fn().mockRejectedValue(new Error('temporary FCM outage'));
  firebase.messaging.mockReturnValue({ sendEachForMulticast: send });
  const payload = {
    title: 'New message',
    body: 'Hello',
    data: { conversationId: 'c1', messageId: 'm1' },
    dedupeKey: 'message:m1',
  };

  await createForUser('recipient-1', payload);
  await createForUser('recipient-1', payload);

  expect(Notification.findOrCreate).toHaveBeenCalledTimes(2);
  expect(Notification.create).not.toHaveBeenCalled();
  expect(send).toHaveBeenCalledTimes(1);
  expect(send).toHaveBeenCalledWith(expect.objectContaining({ tokens: ['fcm-token'] }));
});
