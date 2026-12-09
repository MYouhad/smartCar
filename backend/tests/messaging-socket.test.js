const emittedEvents = [];
const mockIo = {
  use: jest.fn(),
  on: jest.fn(),
  to: jest.fn((room) => ({ emit: (event, payload) => emittedEvents.push({ room, event, payload }) })),
};
jest.mock('socket.io', () => ({
  Server: jest.fn(() => mockIo),
}));
jest.mock('../src/config/firebase', () => ({
  auth: () => ({
    verifyIdToken: jest.fn(async (token) => {
      if (token === 'valid-token') return { uid: 'firebase-passenger' };
      throw new Error('invalid token');
    }),
  }),
}));
jest.mock('../src/repositories/messaging/messaging.repository', () => ({
  canAccessConversation: jest.fn(async (uid, id) =>
    ['firebase-passenger', 'firebase-driver'].includes(uid) &&
      id === 'confirmed-conversation'),
  sendMessage: jest.fn(async () => ({
    id: 'message-1',
    conversationId: 'confirmed-conversation',
    senderId: 'passenger-id',
    text: 'Persisted',
  })),
  markConversationRead: jest.fn(async () => ({
    conversationId: 'confirmed-conversation',
    readerId: 'passenger-id',
    messageIds: ['message-0'],
    count: 1,
    readAt: '2026-12-03T10:05:00.000Z',
  })),
}));

const { attachMessagingSocket, emitNewMessage, emitReadReceipt, conversationRoom } =
  require('../src/modules/messaging/messaging.socket');
const repository = require('../src/repositories/messaging/messaging.repository');
const messagingController = require('../src/modules/messaging/messaging.controller');

beforeEach(() => {
  jest.clearAllMocks();
  emittedEvents.length = 0;
});

function createSocket(firebaseUid = 'firebase-passenger', id = 'socket-1') {
  const handlers = {};
  const rooms = new Set();
  return {
    id,
    handlers,
    rooms,
    data: { firebaseUid },
    emit: jest.fn(),
    on: (event, handler) => { handlers[event] = handler; },
    join: jest.fn(async (room) => rooms.add(room)),
    leave: jest.fn((room) => rooms.delete(room)),
  };
}

function connectionHandler() {
  return mockIo.on.mock.calls.find(([event]) => event === 'connection')[1];
}

async function joinConversation(socket, conversationId = 'confirmed-conversation') {
  const ack = jest.fn();
  await socket.handlers['conversation:join']({ conversationId }, ack);
  return ack.mock.calls[0][0];
}

async function sendTyping(socket, event, payload = {}) {
  const ack = jest.fn();
  await socket.handlers[event]({ conversationId: 'confirmed-conversation', ...payload }, ack);
  return ack.mock.calls[0][0];
}

test('requires a valid Firebase token and stores its uid on the socket', async () => {
  attachMessagingSocket({});
  const middleware = mockIo.use.mock.calls[0][0];
  const socket = { handshake: { auth: { token: 'valid-token' } }, data: {} };
  const next = jest.fn();
  await middleware(socket, next);
  expect(next).toHaveBeenCalledWith();
  expect(socket.data.firebaseUid).toBe('firebase-passenger');

  await middleware({ handshake: { auth: {} }, data: {} }, next);
  expect(next).toHaveBeenLastCalledWith(expect.any(Error));
  await middleware({ handshake: { auth: { token: 'invalid' } }, data: {} }, next);
  expect(next).toHaveBeenLastCalledWith(expect.any(Error));
});

test('joins only conversations authorized by confirmed-booking access checks', async () => {
  attachMessagingSocket({});
  const connection = connectionHandler();
  const socket = createSocket();
  connection(socket);

  const allowedAck = jest.fn();
  await socket.handlers['conversation:join']({ conversationId: 'confirmed-conversation' }, allowedAck);
  expect(repository.canAccessConversation).toHaveBeenCalledWith(
    'firebase-passenger',
    'confirmed-conversation',
  );
  expect(socket.join).toHaveBeenCalledWith(conversationRoom('confirmed-conversation'));
  expect(allowedAck).toHaveBeenCalledWith({ ok: true });

  const deniedAck = jest.fn();
  await socket.handlers['conversation:join']({ conversationId: 'someone-elses-chat' }, deniedAck);
  expect(socket.join).toHaveBeenCalledTimes(1);
  expect(deniedAck).toHaveBeenCalledWith({ ok: false, error: 'Conversation not found' });

  const malformedAck = jest.fn();
  await socket.handlers['conversation:join']({}, malformedAck);
  expect(malformedAck).toHaveBeenCalledWith({ ok: false, error: 'conversationId is required' });
});

test('leaves rooms and emits persisted messages only to their conversation room', async () => {
  attachMessagingSocket({});
  const connection = connectionHandler();
  const socket = createSocket();
  connection(socket);
  await joinConversation(socket);
  socket.handlers['conversation:leave']({ conversationId: 'confirmed-conversation' });
  expect(socket.leave).toHaveBeenCalledWith(conversationRoom('confirmed-conversation'));

  const message = { id: 'm1', conversationId: 'confirmed-conversation', text: 'Hi' };
  emitNewMessage(mockIo, message);
  expect(mockIo.to).toHaveBeenCalledWith(conversationRoom(message.conversationId));
  expect(emittedEvents).toContainEqual({
    room: conversationRoom(message.conversationId), event: 'message:new', payload: message,
  });
});

test('REST send emits only after repository persistence succeeds', async () => {
  attachMessagingSocket({});
  messagingController.setMessagingSocket(mockIo);
  const typingSocket = createSocket('firebase-passenger', 'rest-send');
  connectionHandler()(typingSocket);
  await joinConversation(typingSocket);
  await sendTyping(typingSocket, 'typing:start');
  const req = {
    user: { uid: 'firebase-passenger' },
    params: { id: 'confirmed-conversation' },
    body: { text: 'Persisted' },
  };
  const res = { status: jest.fn().mockReturnThis(), json: jest.fn() };

  await messagingController.send(req, res);
  expect(repository.sendMessage).toHaveBeenCalledWith(
    'firebase-passenger',
    'confirmed-conversation',
    'Persisted',
  );
  expect(emittedEvents.some(({ event, payload }) => event === 'message:new' &&
    payload.conversationId === 'confirmed-conversation')).toBe(true);
  expect(emittedEvents.filter(({ event }) => event === 'typing:stop')).toHaveLength(1);
  expect(res.status).toHaveBeenCalledWith(201);

  repository.sendMessage.mockResolvedValueOnce(null);
  emittedEvents.length = 0;
  await messagingController.send(req, res);
  expect(emittedEvents).toHaveLength(0);
});

test('REST markRead emits message:read only after persistence updates messages', async () => {
  messagingController.setMessagingSocket(mockIo);

  const req = { user: { uid: 'firebase-passenger' }, params: { id: 'confirmed-conversation' } };
  const res = { status: jest.fn().mockReturnThis(), json: jest.fn() };

  await messagingController.markRead(req, res);
  expect(repository.markConversationRead).toHaveBeenCalledWith('firebase-passenger', 'confirmed-conversation');
  expect(mockIo.to).toHaveBeenCalledWith(conversationRoom('confirmed-conversation'));
  expect(emittedEvents).toContainEqual(expect.objectContaining({
    event: 'message:read', payload: expect.objectContaining({
      conversationId: 'confirmed-conversation', messageIds: ['message-0'], count: 1,
    }),
  }));
  expect(res.json).toHaveBeenCalledWith(expect.objectContaining({ count: 1 }));

  emittedEvents.length = 0;
  repository.markConversationRead.mockResolvedValueOnce({
    conversationId: 'confirmed-conversation',
    readerId: 'passenger-id',
    messageIds: [],
    count: 0,
    readAt: null,
  });
  await messagingController.markRead(req, res);
  expect(emittedEvents).toHaveLength(0);

  repository.markConversationRead.mockResolvedValueOnce(null);
  await messagingController.markRead(req, res);
  expect(res.status).toHaveBeenCalledWith(404);
  expect(emittedEvents).toHaveLength(0);

  emitReadReceipt(mockIo, { conversationId: 'c2', messageIds: ['m2'], count: 1, readAt: '2026-12-03T10:06:00.000Z' });
  expect(mockIo.to).toHaveBeenCalledWith(conversationRoom('c2'));
  expect(emittedEvents).toContainEqual(expect.objectContaining({
    event: 'message:read', payload: expect.objectContaining({ conversationId: 'c2' }),
  }));
});

test('rejects typing from unauthorized sockets and before room join', async () => {
  attachMessagingSocket({});
  const connection = connectionHandler();
  const socket = createSocket('firebase-passenger', 'not-joined');
  connection(socket);
  expect(await sendTyping(socket, 'typing:start', { senderId: 'spoofed' })).toEqual({
    ok: false, error: 'Conversation not found',
  });

  const denied = createSocket('outsider', 'outsider');
  connection(denied);
  await joinConversation(denied);
  expect(await sendTyping(denied, 'typing:start')).toEqual({
    ok: false, error: 'Conversation not found',
  });
  expect(emittedEvents.filter(({ event }) => event.startsWith('typing:'))).toHaveLength(0);
});

test('broadcasts authenticated sender identity only when that user becomes active', async () => {
  attachMessagingSocket({});
  const connection = connectionHandler();
  const first = createSocket('firebase-passenger', 'device-a');
  const second = createSocket('firebase-passenger', 'device-b');
  connection(first);
  connection(second);
  await joinConversation(first);
  await joinConversation(second);

  await sendTyping(first, 'typing:start', { senderId: 'spoofed-user' });
  await sendTyping(second, 'typing:start');
  expect(emittedEvents.filter(({ event }) => event === 'typing:start')).toEqual([{
    room: conversationRoom('confirmed-conversation'),
    event: 'typing:start',
    payload: { conversationId: 'confirmed-conversation', senderId: 'firebase-passenger' },
  }]);

  await sendTyping(first, 'typing:stop');
  expect(emittedEvents.filter(({ event }) => event === 'typing:stop')).toHaveLength(0);
  await sendTyping(second, 'typing:stop');
  expect(emittedEvents.filter(({ event }) => event === 'typing:stop')).toHaveLength(1);
});

test('tracks concurrent participants independently and emits their own transitions', async () => {
  attachMessagingSocket({});
  const connection = connectionHandler();
  const passenger = createSocket('firebase-passenger', 'passenger');
  const driver = createSocket('firebase-driver', 'driver');
  connection(passenger);
  connection(driver);
  await joinConversation(passenger);
  await joinConversation(driver);
  await sendTyping(passenger, 'typing:start');
  await sendTyping(driver, 'typing:start');
  await sendTyping(passenger, 'typing:stop');
  expect(emittedEvents.filter(({ event }) => event === 'typing:stop').map(({ payload }) => payload.senderId))
    .toEqual(['firebase-passenger']);
  expect(emittedEvents.filter(({ event }) => event === 'typing:start').map(({ payload }) => payload.senderId))
    .toEqual(['firebase-passenger', 'firebase-driver']);
  await sendTyping(driver, 'typing:stop');
});

test('sends current typing presence directly to a participant joining after a start', async () => {
  attachMessagingSocket({});
  const connection = connectionHandler();
  const sender = createSocket('firebase-passenger', 'active-sender');
  const lateJoiner = createSocket('firebase-driver', 'late-joiner');
  connection(sender);
  connection(lateJoiner);
  await joinConversation(sender);
  await sendTyping(sender, 'typing:start');

  await joinConversation(lateJoiner);
  expect(lateJoiner.emit).toHaveBeenCalledWith('typing:start', {
    conversationId: 'confirmed-conversation',
    senderId: 'firebase-passenger',
  });
  await sendTyping(sender, 'typing:stop');
});

test('expires presence safely and ignores stale inactivity timers', async () => {
  jest.useFakeTimers();
  try {
    attachMessagingSocket({});
    const connection = connectionHandler();
    const socket = createSocket('firebase-passenger', 'timer-socket');
    connection(socket);
    await joinConversation(socket);
    await sendTyping(socket, 'typing:start');
    jest.advanceTimersByTime(2000);
    await sendTyping(socket, 'typing:start');
    jest.advanceTimersByTime(1000);
    expect(emittedEvents.filter(({ event }) => event === 'typing:stop')).toHaveLength(0);
    jest.advanceTimersByTime(1000);
    expect(emittedEvents.filter(({ event }) => event === 'typing:stop')).toHaveLength(0);
    jest.advanceTimersByTime(1000);
    expect(emittedEvents.filter(({ event }) => event === 'typing:stop')).toHaveLength(1);
  } finally {
    jest.useRealTimers();
  }
});

test('cleans up on explicit message submission, room leave, and disconnect', async () => {
  attachMessagingSocket({});
  const connection = connectionHandler();
  const socket = createSocket('firebase-passenger', 'cleanup');
  connection(socket);
  await joinConversation(socket);
  await sendTyping(socket, 'typing:start');
  socket.handlers['message:send']({ conversationId: 'confirmed-conversation' });
  expect(emittedEvents.filter(({ event }) => event === 'typing:stop')).toHaveLength(1);

  await sendTyping(socket, 'typing:start');
  socket.handlers['conversation:leave']({ conversationId: 'confirmed-conversation' });
  expect(emittedEvents.filter(({ event }) => event === 'typing:stop')).toHaveLength(2);

  await joinConversation(socket);
  await sendTyping(socket, 'typing:start');
  socket.handlers.disconnect();
  expect(emittedEvents.filter(({ event }) => event === 'typing:stop')).toHaveLength(3);
});
