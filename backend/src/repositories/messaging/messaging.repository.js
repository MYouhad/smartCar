const { Op, col, fn } = require('sequelize');
const Conversation = require('../../models/conversation');
const Message = require('../../models/message');
const Booking = require('../../models/booking');
const Trip = require('../../models/trip');
const { User } = require('../../services/authentication/authentication.service');
const { findOwnerId } = require('../driver-owner');

async function participantBookingWhere(userId) {
  const tripIds = await Trip.findAll({ where: { driverId: userId }, attributes: ['id'], raw: true });
  return { status: 'CONFIRMED', [Op.or]: [{ passengerId: userId }, { tripId: { [Op.in]: tripIds.map((trip) => trip.id) } }] };
}

const DEFAULT_MESSAGE_PAGE_SIZE = 30;
const MAX_MESSAGE_PAGE_SIZE = 100;
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function encodeCursor(message) {
  return Buffer.from(JSON.stringify({ sentAt: new Date(message.createdAt).toISOString(), id: message.id })).toString('base64url');
}

function decodeCursor(cursor) {
  if (cursor === undefined) return null;
  try {
    if (typeof cursor !== 'string' || cursor.length > 256) throw new Error();
    const value = JSON.parse(Buffer.from(cursor, 'base64url').toString('utf8'));
    if (!value || typeof value.sentAt !== 'string' || !Number.isFinite(Date.parse(value.sentAt)) || !UUID_PATTERN.test(value.id)) throw new Error();
    return { sentAt: new Date(value.sentAt), id: value.id };
  } catch (_) {
    const error = new Error('Invalid message cursor');
    error.statusCode = 400;
    error.publicMessage = error.message;
    throw error;
  }
}

function serializeMessage(message) {
  return { id: message.id, conversationId: message.conversationId, senderId: message.senderId, text: message.text, sentAt: message.createdAt, readAt: message.readAt || null };
}

async function markConversationRead(firebaseUid, conversationId) {
  const access = await authorizedConversation(firebaseUid, conversationId);
  if (!access) return null;
  const unread = await Message.findAll({
    where: { conversationId, senderId: { [Op.ne]: access.userId }, readAt: null },
    attributes: ['id'],
    order: [['createdAt', 'ASC'], ['id', 'ASC']],
  });
  if (!unread.length) return { conversationId, readerId: access.userId, messageIds: [], count: 0, readAt: null };
  const candidateIds = unread.map(({ id }) => id);
  const readAt = new Date();
  const [changed = 0] = await Message.update({ readAt }, { where: { id: candidateIds, readAt: null } });
  if (!changed) return { conversationId, readerId: access.userId, messageIds: [], count: 0, readAt: null };
  let messageIds = candidateIds;
  if (changed < candidateIds.length) {
    const updated = await Message.findAll({
      where: { id: candidateIds, readAt },
      attributes: ['id'],
      order: [['createdAt', 'ASC'], ['id', 'ASC']],
    });
    messageIds = updated.length ? updated.map(({ id }) => id) : candidateIds.slice(0, changed);
  }
  return { conversationId, readerId: access.userId, messageIds, count: messageIds.length, readAt };
}

async function list(firebaseUid) {
  const userId = await findOwnerId(firebaseUid);
  if (!userId) return [];
  const bookingWhere = await participantBookingWhere(userId);
  const bookings = await Booking.findAll({ where: bookingWhere, include: [{ model: Trip, as: 'trip' }, { model: User, as: 'passenger', attributes: ['id', 'fullName'] }] });
  const result = [];
  for (const booking of bookings) {
    const [conversation] = await Conversation.findOrCreate({ where: { bookingId: booking.id }, defaults: { bookingId: booking.id } });
    const other = booking.passengerId === userId ? booking.trip?.driverId : booking.passengerId;
    const otherUser = other ? await User.findByPk(other, { attributes: ['id', 'fullName'] }) : null;
    const last = await Message.findOne({ where: { conversationId: conversation.id }, order: [['createdAt', 'DESC']] });
    result.push({ id: conversation.id, bookingId: booking.id, tripId: booking.tripId, otherParticipant: otherUser, lastMessage: last ? serializeMessage(last) : null });
  }

  if (result.length === 0) return result;
  const unreadRows = await Message.findAll({
    attributes: [
      'conversationId',
      [fn('COUNT', col('id')), 'unreadCount'],
    ],
    where: {
      conversationId: { [Op.in]: result.map(({ id }) => id) },
      senderId: { [Op.ne]: userId },
      readAt: null,
    },
    group: ['conversationId'],
    raw: true,
  });
  const unreadCounts = new Map(unreadRows.map((row) => [
    row.conversationId,
    Number(row.unreadCount) || 0,
  ]));
  for (const conversation of result) {
    conversation.unreadCount = unreadCounts.get(conversation.id) ?? 0;
  }
  return result;
}

async function authorizedConversation(firebaseUid, conversationId) {
  const userId = await findOwnerId(firebaseUid);
  if (!userId) return null;
  const conversation = await Conversation.findByPk(conversationId, { include: [{ model: Booking, as: 'booking', where: { status: 'CONFIRMED' }, include: [{ model: Trip, as: 'trip' }] }] });
  if (!conversation) return null;
  const booking = conversation.booking;
  return booking.passengerId === userId || booking.trip?.driverId === userId ? { conversation, userId } : null;
}

async function getMessages(firebaseUid, conversationId, { cursor, limit = DEFAULT_MESSAGE_PAGE_SIZE } = {}) {
  if (!Number.isInteger(limit) || limit < 1 || limit > MAX_MESSAGE_PAGE_SIZE) {
    const error = new Error(`Message page size must be between 1 and ${MAX_MESSAGE_PAGE_SIZE}`);
    error.statusCode = 400;
    error.publicMessage = error.message;
    throw error;
  }
  const access = await authorizedConversation(firebaseUid, conversationId);
  if (!access) return null;
  const position = decodeCursor(cursor);
  const where = { conversationId };
  if (position) where[Op.or] = [
    { createdAt: { [Op.lt]: position.sentAt } },
    { createdAt: position.sentAt, id: { [Op.lt]: position.id } },
  ];
  const rows = await Message.findAll({ where, limit: limit + 1, order: [['createdAt', 'DESC'], ['id', 'DESC']] });
  const hasMore = rows.length > limit;
  const page = rows.slice(0, limit).reverse();
  return { messages: page.map(serializeMessage), hasMore, nextCursor: hasMore && page.length ? encodeCursor(page[0]) : null };
}

async function canAccessConversation(firebaseUid, conversationId) {
  return Boolean(await authorizedConversation(firebaseUid, conversationId));
}

async function sendMessage(firebaseUid, conversationId, text) {
  if (typeof text !== 'string' || !text.trim() || text.trim().length > 5000) {
    const error = new Error('Message text must contain 1 to 5000 characters');
    error.statusCode = 400;
    error.publicMessage = error.message;
    throw error;
  }
  const access = await authorizedConversation(firebaseUid, conversationId);
  if (!access) return null;
  const message = await Message.create({ conversationId, senderId: access.userId, text: text.trim() });
  return serializeMessage(message);
}

module.exports = { list, getMessages, sendMessage, markConversationRead, canAccessConversation, encodeCursor, decodeCursor, DEFAULT_MESSAGE_PAGE_SIZE, MAX_MESSAGE_PAGE_SIZE };
