const {
  registerMessagePersistedHook,
  emitMessagePersisted,
} = require('../src/modules/messaging/message-persisted-hooks');

afterEach(() => {
  // Keep this module's process-wide hook registry isolated between tests.
  registered.splice(0).forEach((unregister) => unregister());
});

const registered = [];

function add(handler) {
  const unregister = registerMessagePersistedHook(handler);
  registered.push(unregister);
  return unregister;
}

test('registers and dispatches a persisted message to a handler', async () => {
  const handler = jest.fn();
  add(handler);
  const message = { id: 'message-1', conversationId: 'conversation-1' };

  await emitMessagePersisted(message);

  expect(handler).toHaveBeenCalledTimes(1);
  expect(handler).toHaveBeenCalledWith(message);
});

test('isolates a throwing hook and still dispatches to other handlers', async () => {
  const failing = jest.fn(async () => { throw new Error('integration failed'); });
  const succeeding = jest.fn();
  add(failing);
  add(succeeding);

  await expect(emitMessagePersisted({ id: 'message-2' })).resolves.toBeUndefined();

  expect(failing).toHaveBeenCalledTimes(1);
  expect(succeeding).toHaveBeenCalledTimes(1);
});

test('dispatches to every registered handler', async () => {
  const first = jest.fn();
  const second = jest.fn();
  const third = jest.fn();
  add(first);
  add(second);
  add(third);

  const message = { id: 'message-3' };
  await emitMessagePersisted(message);

  for (const handler of [first, second, third]) {
    expect(handler).toHaveBeenCalledTimes(1);
    expect(handler).toHaveBeenCalledWith(message);
  }
});

test('unregisters a hook so it does not receive later messages', async () => {
  const handler = jest.fn();
  const unregister = add(handler);

  unregister();
  await emitMessagePersisted({ id: 'message-4' });

  expect(handler).not.toHaveBeenCalled();
});
