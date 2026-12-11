const { Op } = require('sequelize');
const Notification = require('../../models/notification');
const DeviceToken = require('../../models/device-token');
const { findOwnerId } = require('../driver-owner');

const DEFAULT_NOTIFICATION_PAGE_SIZE = 20;
const MAX_NOTIFICATION_PAGE_SIZE = 50;
const NOTIFICATION_ID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function invalidQuery(message) {
  const error = new Error(message);
  error.statusCode = 400;
  error.publicMessage = message;
  return error;
}

function parsePageSize(value) {
  if (value === undefined || value === null) return DEFAULT_NOTIFICATION_PAGE_SIZE;
  const parsed = typeof value === 'number'
    ? value
    : typeof value === 'string' && /^\d+$/.test(value) ? Number(value) : NaN;
  if (!Number.isInteger(parsed) || parsed < 1 || parsed > MAX_NOTIFICATION_PAGE_SIZE) {
    throw invalidQuery(`Notification page size must be between 1 and ${MAX_NOTIFICATION_PAGE_SIZE}`);
  }
  return parsed;
}

function encodeCursor(notification) {
  return Buffer.from(JSON.stringify({
    createdAt: new Date(notification.createdAt).toISOString(),
    id: notification.id,
  })).toString('base64url');
}

function decodeCursor(cursor) {
  if (cursor === undefined || cursor === null) return null;
  try {
    if (typeof cursor !== 'string' || cursor.length > 256) throw new Error();
    const value = JSON.parse(Buffer.from(cursor, 'base64url').toString('utf8'));
    if (!value || typeof value.createdAt !== 'string'
      || !Number.isFinite(Date.parse(value.createdAt))
      || typeof value.id !== 'string' || !NOTIFICATION_ID_PATTERN.test(value.id)) {
      throw new Error();
    }
    return { createdAt: new Date(value.createdAt), id: value.id };
  } catch (_) {
    throw invalidQuery('Invalid notification cursor');
  }
}

function normalizeNotificationData(value) {
  if (typeof value === 'string') {
    try {
      const parsed = JSON.parse(value);
      return parsed && typeof parsed === 'object' && !Array.isArray(parsed) ? parsed : {};
    } catch (_) {
      return {};
    }
  }
  return value && typeof value === 'object' && !Array.isArray(value) ? value : {};
}

async function registerToken(firebaseUid, token, platform = null) {
  const userId = await findOwnerId(firebaseUid);
  if (!userId) return null;
  const [record, created] = await DeviceToken.findOrCreate({
    where: { token },
    defaults: { userId, token, platform },
  });
  if (!created && (record.userId !== userId || record.platform !== platform)) {
    await record.update({ userId, platform });
  }
  return { id: record.id, platform };
}

async function unregisterToken(firebaseUid, token) {
  const userId = await findOwnerId(firebaseUid);
  if (!userId) return false;
  const record = await DeviceToken.findOne({ where: { token, userId } });
  if (!record) return false;
  await record.destroy();
  return true;
}

async function list(firebaseUid, { limit: requestedLimit, cursor } = {}) {
  const limit = parsePageSize(requestedLimit);
  const position = decodeCursor(cursor);
  const userId = await findOwnerId(firebaseUid);
  if (!userId) return null;
  const where = { userId };
  if (position) {
    where[Op.or] = [
      { createdAt: { [Op.lt]: position.createdAt } },
      { createdAt: position.createdAt, id: { [Op.lt]: position.id } },
    ];
  }
  const [rows, unreadCount] = await Promise.all([
    Notification.findAll({
      where,
      limit: limit + 1,
      order: [['createdAt', 'DESC'], ['id', 'DESC']],
    }),
    Notification.count({ where: { userId, readAt: null } }),
  ]);
  const hasMore = rows.length > limit;
  const pageRows = rows.slice(0, limit);
  return {
    notifications: pageRows.map((row) => ({
      id: row.id,
      title: row.title,
      body: row.body,
      data: normalizeNotificationData(row.data),
      readAt: row.readAt,
      createdAt: row.createdAt,
    })),
    unreadCount: Number(unreadCount) || 0,
    hasMore,
    nextCursor: hasMore && pageRows.length > 0
      ? encodeCursor(pageRows[pageRows.length - 1])
      : null,
  };
}

async function markRead(firebaseUid, notificationId) {
  const userId = await findOwnerId(firebaseUid);
  if (!userId) return null;
  const notification = await Notification.findOne({
    where: { id: notificationId, userId },
  });
  if (!notification) return null;
  if (!notification.readAt) await notification.update({ readAt: new Date() });
  return {
    id: notification.id,
    readAt: notification.readAt || notification.updatedAt,
  };
}

module.exports = {
  registerToken,
  unregisterToken,
  list,
  markRead,
  encodeCursor,
  decodeCursor,
  DEFAULT_NOTIFICATION_PAGE_SIZE,
  MAX_NOTIFICATION_PAGE_SIZE,
};
