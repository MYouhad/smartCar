jest.mock('../src/models/conversation', () => ({ findByPk: jest.fn() }));
jest.mock('../src/models/booking', () => ({}));
jest.mock('../src/models/trip', () => ({}));
jest.mock('../src/services/notifications/push-notification.service', () => ({ createForUser: jest.fn() }));
jest.mock('../src/repositories/messaging/messaging.repository', () => ({ sendMessage: jest.fn() }));
jest.mock('../src/modules/messaging/messaging.socket', () => ({
  clearTypingForUser: jest.fn(),
  emitNewMessage: jest.fn(),
}));

const Conversation = require('../src/models/conversation');
const push = require('../src/services/notifications/push-notification.service');
const repository = require('../src/repositories/messaging/messaging.repository');
const socket = require('../src/modules/messaging/messaging.socket');
const controller = require('../src/modules/messaging/messaging.controller');
const { notifyMessageRecipient } = require('../src/modules/notifications/messaging-push.integration');
const { registerMessagePersistedHook, emitMessagePersisted } = require('../src/modules/messaging/message-persisted-hooks');

beforeEach(() => {
  jest.clearAllMocks();
  Conversation.findByPk.mockResolvedValue({ booking: { passengerId: 'passenger-id', trip: { driverId: 'driver-id' } } });
});

test('notification integration targets the other confirmed booking participant', async () => {
  const message = { id: 'm1', conversationId: 'c1', senderId: 'passenger-id', text: 'Ready' };
  await notifyMessageRecipient(message);
  expect(push.createForUser).toHaveBeenCalledWith('driver-id', expect.objectContaining({ dedupeKey: 'message:m1' }));
});

test('notification integration never sends to the sender or a nonparticipant', async () => {
  await notifyMessageRecipient({ id: 'm2', conversationId: 'c1', senderId: 'driver-id', text: 'Hi' });
  await notifyMessageRecipient({ id: 'm3', conversationId: 'c1', senderId: 'outsider', text: 'Hi' });
  expect(push.createForUser).toHaveBeenCalledTimes(1);
  expect(push.createForUser).toHaveBeenCalledWith('passenger-id', expect.anything());
});

test('failed optional integration handlers do not reject persisted message processing', async () => {
  const unregister = registerMessagePersistedHook(async () => { throw new Error('push unavailable'); });
  await expect(emitMessagePersisted({ id: 'm4' })).resolves.toBeUndefined();
  unregister();
});

test('Messaging invokes optional integrations only after persistence and keeps socket output core-owned', async () => {
  const message = { id: 'm5', conversationId: 'c1', senderId: 'p1', text: 'Persisted' };
  const order = [];
  repository.sendMessage.mockImplementation(async () => { order.push('persist'); return message; });
  const unregister = registerMessagePersistedHook(async (persisted) => {
    expect(persisted).toEqual(message);
    order.push('integration');
  });
  const res = { status: jest.fn().mockReturnThis(), json: jest.fn() };
  await controller.send({ user: { uid: 'firebase-p' }, params: { id: 'c1' }, body: { text: 'Persisted' } }, res);
  expect(order).toEqual(['persist', 'integration']);
  expect(socket.clearTypingForUser).toHaveBeenCalledWith(undefined, 'c1', 'firebase-p');
  expect(socket.emitNewMessage).toHaveBeenCalledWith(undefined, message);
  expect(res.status).toHaveBeenCalledWith(201);
  unregister();
});
