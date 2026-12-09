const handlers = new Set();

function registerMessagePersistedHook(handler) {
  handlers.add(handler);
  return () => handlers.delete(handler);
}

async function emitMessagePersisted(message) {
  await Promise.all([...handlers].map(async (handler) => {
    try { await handler(message); } catch (_) { /* Integration failures do not affect Messaging. */ }
  }));
}

module.exports = { registerMessagePersistedHook, emitMessagePersisted };
