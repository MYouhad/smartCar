jest.mock('../src/models/conversation', () => ({ findByPk: jest.fn(), findOrCreate: jest.fn() }));
jest.mock('../src/models/message', () => ({ findAll: jest.fn(), findOne: jest.fn(), create: jest.fn(), update: jest.fn() }));
jest.mock('../src/models/booking', () => ({ findAll: jest.fn() }));
jest.mock('../src/models/trip', () => ({ findAll: jest.fn() }));
jest.mock('../src/services/authentication/authentication.service', () => ({ User: { findByPk: jest.fn() } }));
jest.mock('../src/repositories/driver-owner', () => ({
  findOwnerId: jest.fn(async (uid) => ({ passenger: 'p1', driver: 'd1', outsider: 'x1' }[uid] || null)),
}));

const Conversation = require('../src/models/conversation');
const Message = require('../src/models/message');
const Booking = require('../src/models/booking');
const Trip = require('../src/models/trip');
const { User } = require('../src/services/authentication/authentication.service');
const repository = require('../src/repositories/messaging/messaging.repository');
const booking = { status: 'CONFIRMED', passengerId: 'p1', trip: { driverId: 'd1' } };
const row = { id: 'c1', booking };
const messageIds = ['00000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000003'];

beforeEach(() => {
  jest.clearAllMocks();
  Conversation.findByPk.mockImplementation(async (_id, options) => {
    const status = options.include[0].where.status;
    return booking.status === status ? row : null;
  });
});

test.each([['passenger', 'p1'], ['driver', 'd1']])('persists messages as the authorized participant for %s', async (uid, userId) => {
  Message.create.mockResolvedValue({ id: 'm1', conversationId: 'c1', senderId: userId, text: 'Hi', createdAt: new Date(0) });
  const result = await repository.sendMessage(uid, 'c1', ' Hi ');
  expect(result).toMatchObject({ senderId: userId, text: 'Hi' });
  expect(result.recipientUserId).toBeUndefined();
  expect(Message.create).toHaveBeenCalledWith({ conversationId: 'c1', senderId: userId, text: 'Hi' });
});

test('paginates in stable chronological order across equal timestamps and returns a cursor only when more rows exist', async () => {
  const timestamp = new Date('2026-01-01T00:00:00.000Z');
  Message.findAll.mockResolvedValue([
    { id: messageIds[2], createdAt: timestamp, conversationId: 'c1', senderId: 'p1', text: '3' },
    { id: messageIds[1], createdAt: timestamp, conversationId: 'c1', senderId: 'p1', text: '2' },
    { id: messageIds[0], createdAt: timestamp, conversationId: 'c1', senderId: 'p1', text: '1' },
  ]);
  const page = await repository.getMessages('passenger', 'c1', { limit: 2 });
  expect(page.messages.map((message) => message.id)).toEqual(messageIds.slice(1, 3));
  expect(page.hasMore).toBe(true);
  expect(repository.decodeCursor(page.nextCursor)).toEqual({ sentAt: timestamp, id: messageIds[1] });
  const options = Message.findAll.mock.calls[0][0];
  expect(options.order).toEqual([['createdAt', 'DESC'], ['id', 'DESC']]);
  expect(options.limit).toBe(3);
  expect(options.where.conversationId).toBe('c1');
  Message.findAll.mockResolvedValue([{ id: messageIds[0], createdAt: timestamp, conversationId: 'c1', senderId: 'p1', text: '1' }]);
  const older = await repository.getMessages('passenger', 'c1', { limit: 2, cursor: page.nextCursor });
  expect(older.messages.map((message) => message.id)).toEqual([messageIds[0]]);
  expect(older.hasMore).toBe(false);
  expect(older.nextCursor).toBeNull();
});

test('rejects invalid cursors and page sizes and does not read for unauthorized users', async () => {
  await expect(repository.getMessages('passenger', 'c1', { cursor: 'broken' })).rejects.toMatchObject({ statusCode: 400 });
  await expect(repository.getMessages('passenger', 'c1', { limit: 101 })).rejects.toMatchObject({ statusCode: 400 });
  await expect(repository.getMessages('outsider', 'c1', { cursor: 'broken' })).resolves.toBeNull();
  expect(Message.findAll).not.toHaveBeenCalled();
});

test.each([['outsider', 'c1'], ['passenger', 'missing']])('denies nonparticipant or unknown conversation', async (uid, id) => {
  if (id === 'missing') Conversation.findByPk.mockResolvedValue(null);
  expect(await repository.getMessages(uid, id)).toBeNull();
  expect(await repository.sendMessage(uid, id, 'Hi')).toBeNull();
  expect(Message.create).not.toHaveBeenCalled();
});

test('denies a conversation if its booking is no longer confirmed', async () => {
  booking.status = 'CANCELLED';
  expect(await repository.getMessages('passenger', 'c1')).toBeNull();
  expect(await repository.sendMessage('driver', 'c1', 'Hi')).toBeNull();
  expect(Message.create).not.toHaveBeenCalled();
  booking.status = 'CONFIRMED';
});

test('marks only incoming unread messages and returns an idempotent receipt', async () => {
  Message.findAll.mockResolvedValueOnce([{ id: 'incoming-1' }, { id: 'incoming-2' }]);
  Message.update.mockResolvedValueOnce([2]);
  const receipt = await repository.markConversationRead('passenger', 'c1');
  expect(Message.findAll).toHaveBeenCalledWith(expect.objectContaining({
    where: expect.objectContaining({ conversationId: 'c1', senderId: { [require('sequelize').Op.ne]: 'p1' }, readAt: null }),
    order: [['createdAt', 'ASC'], ['id', 'ASC']],
  }));
  expect(Message.update).toHaveBeenCalledWith(expect.objectContaining({ readAt: expect.any(Date) }), expect.objectContaining({ where: expect.objectContaining({ readAt: null }) }));
  expect(receipt).toMatchObject({ readerId: 'p1', messageIds: ['incoming-1', 'incoming-2'], count: 2, readAt: expect.any(Date) });
  Message.findAll.mockResolvedValueOnce([]);
  expect(await repository.markConversationRead('passenger', 'c1')).toMatchObject({ messageIds: [], count: 0, readAt: null });
});

test('rejects unauthorized reads and preserves own messages', async () => {
  expect(await repository.markConversationRead('outsider', 'c1')).toBeNull();
  expect(Message.findAll).not.toHaveBeenCalled();
  Message.findAll.mockResolvedValueOnce([]);
  const result = await repository.markConversationRead('passenger', 'c1');
  expect(result.count).toBe(0);
  expect(Message.update).not.toHaveBeenCalled();
});

test('handles concurrent partial or zero-row read updates accurately', async () => {
  Message.findAll
    .mockResolvedValueOnce([{ id: 'incoming-1' }, { id: 'incoming-2' }])
    .mockResolvedValueOnce([{ id: 'incoming-2' }]);
  Message.update.mockResolvedValueOnce([1]);
  const partial = await repository.markConversationRead('passenger', 'c1');
  expect(partial).toMatchObject({
    readerId: 'p1',
    messageIds: ['incoming-2'],
    count: 1,
    readAt: expect.any(Date),
  });

  Message.findAll.mockResolvedValueOnce([{ id: 'incoming-1' }]);
  Message.update.mockResolvedValueOnce([0]);
  const empty = await repository.markConversationRead('passenger', 'c1');
  expect(empty).toEqual({
    conversationId: 'c1',
    readerId: 'p1',
    messageIds: [],
    count: 0,
    readAt: null,
  });
});

function prepareConversationList() {
  Trip.findAll.mockResolvedValue([{ id: 'trip-1' }]);
  Booking.findAll.mockResolvedValue([
    {
      id: 'booking-1',
      passengerId: 'p1',
      tripId: 'trip-1',
      trip: { driverId: 'd1' },
      passenger: { id: 'p1', fullName: 'Passenger' },
    },
    {
      id: 'booking-2',
      passengerId: 'p1',
      tripId: 'trip-1',
      trip: { driverId: 'd1' },
      passenger: { id: 'p1', fullName: 'Passenger' },
    },
  ]);
  Conversation.findOrCreate
    .mockResolvedValueOnce([{ id: 'c1' }])
    .mockResolvedValueOnce([{ id: 'c2' }]);
  User.findByPk.mockResolvedValue({ id: 'd1', fullName: 'Driver' });
  Message.findOne.mockResolvedValue(null);
}

test('lists unread counts using one grouped query scoped to authorized incoming unread messages', async () => {
  prepareConversationList();
  Message.findAll.mockResolvedValue([
    { conversationId: 'c1', unreadCount: '2' },
  ]);

  const conversations = await repository.list('passenger');

  expect(conversations.map(({ unreadCount }) => unreadCount)).toEqual([2, 0]);
  expect(Message.findAll).toHaveBeenCalledTimes(1);
  const query = Message.findAll.mock.calls[0][0];
  expect(query.where).toEqual({
    conversationId: { [require('sequelize').Op.in]: ['c1', 'c2'] },
    senderId: { [require('sequelize').Op.ne]: 'p1' },
    readAt: null,
  });
  expect(query.group).toEqual(['conversationId']);
  expect(query.raw).toBe(true);
});

test('returns no count query for users without authorized conversations', async () => {
  Trip.findAll.mockResolvedValue([]);
  Booking.findAll.mockResolvedValue([]);

  expect(await repository.list('outsider')).toEqual([]);
  expect(Message.findAll).not.toHaveBeenCalled();
});

test.each([['passenger', 'p1'], ['driver', 'd1']])(
  'scopes unread counts to messages from the other participant for %s',
  async (firebaseUid, userId) => {
    prepareConversationList();
    if (firebaseUid === 'driver') {
      Booking.findAll.mockResolvedValue([
        {
          id: 'booking-1',
          passengerId: 'p1',
          tripId: 'trip-1',
          trip: { driverId: 'd1' },
          passenger: { id: 'p1', fullName: 'Passenger' },
        },
      ]);
      Conversation.findOrCreate.mockReset().mockResolvedValue([{ id: 'c1' }]);
    }
    Message.findAll.mockResolvedValue([{ conversationId: 'c1', unreadCount: 3 }]);

    await repository.list(firebaseUid);

    expect(Message.findAll.mock.calls[0][0].where.senderId).toEqual({
      [require('sequelize').Op.ne]: userId,
    });
  },
);

test('returns different unread totals from each participant perspective', async () => {
  prepareConversationList();
  Message.findAll.mockResolvedValueOnce([
    { conversationId: 'c1', unreadCount: '2' },
    { conversationId: 'c2', unreadCount: '2' },
  ]);
  const passengerConversations = await repository.list('passenger');

  prepareConversationList();
  Message.findAll.mockResolvedValueOnce([
    { conversationId: 'c1', unreadCount: '1' },
    { conversationId: 'c2', unreadCount: '1' },
  ]);
  const driverConversations = await repository.list('driver');

  expect(passengerConversations.map(({ unreadCount }) => unreadCount)).toEqual([2, 2]);
  expect(driverConversations.map(({ unreadCount }) => unreadCount)).toEqual([1, 1]);
  expect(Message.findAll.mock.calls.map(([query]) => query.where.senderId)).toEqual([
    { [require('sequelize').Op.ne]: 'p1' },
    { [require('sequelize').Op.ne]: 'd1' },
  ]);
});

test('reports zero unread after mark-read and the next conversation-list aggregation', async () => {
  Message.findAll
    .mockResolvedValueOnce([{ id: 'incoming-1' }, { id: 'incoming-2' }])
    .mockResolvedValueOnce([]);
  Message.update.mockResolvedValueOnce([2]);
  const receipt = await repository.markConversationRead('passenger', 'c1');
  expect(receipt.count).toBe(2);

  prepareConversationList();
  Message.findAll.mockResolvedValueOnce([]);
  const conversations = await repository.list('passenger');
  expect(conversations.map(({ unreadCount }) => unreadCount)).toEqual([0, 0]);
});

test.each(['', '  ', 'x'.repeat(5001)])('rejects invalid message text (%s)', async (text) => {
  await expect(repository.sendMessage('passenger', 'c1', text)).rejects.toMatchObject({ statusCode: 400 });
  expect(Conversation.findByPk).not.toHaveBeenCalled();
});
