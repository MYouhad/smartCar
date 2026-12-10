const repository = require('../../repositories/messaging/messaging.repository');
const { clearTypingForUser, emitNewMessage, emitReadReceipt } = require('./messaging.socket');
const { emitMessagePersisted } = require('./message-persisted-hooks');

let messagingIo;

function setMessagingSocket(io) {
  messagingIo = io;
}

async function list(req, res) {
  return res.json({ conversations: await repository.list(req.user.uid) });
}

async function messages(req, res) {
  const page = await repository.getMessages(req.user.uid, req.params.id, {
    cursor: req.query.cursor,
    limit: req.query.limit === undefined ? undefined : Number(req.query.limit),
  });
  if (!page) return res.status(404).json({ error: 'Conversation not found' });
  return res.json(Array.isArray(page)
    ? { messages: page, hasMore: false, nextCursor: null }
    : page);
}

async function send(req, res) {
  const result = await repository.sendMessage(req.user.uid, req.params.id, req.body.text);
  if (!result) return res.status(404).json({ error: 'Conversation not found' });
  const message = result;
  clearTypingForUser(messagingIo, req.params.id, req.user.uid);
  emitNewMessage(messagingIo, message);
  await emitMessagePersisted(message);
  return res.status(201).json(message);
}

async function markRead(req, res) {
  const receipt = await repository.markConversationRead(req.user.uid, req.params.id);
  if (!receipt) return res.status(404).json({ error: 'Conversation not found' });
  if (receipt.messageIds.length) {
    emitReadReceipt(messagingIo, receipt);
  }
  return res.json(receipt);
}

module.exports = { list, messages, send, markRead, setMessagingSocket };
