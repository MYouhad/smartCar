const firebase = require('../../config/firebase');
const Notification = require('../../models/notification');
const DeviceToken = require('../../models/device-token');
const { findOwnerId } = require('../../repositories/driver-owner');
const { emitNotification } = require('../../modules/notifications/notification.socket');

const INVALID_TOKEN_CODES = new Set([
  'messaging/invalid-registration-token',
  'messaging/registration-token-not-registered',
]);

function chunks(values, size) {
  const result = [];
  for (let index = 0; index < values.length; index += size) {
    result.push(values.slice(index, index + size));
  }
  return result;
}

async function createForUser(userId, { title, body, data = {}, dedupeKey }) {
  let notification;
  let created = true;
  if (dedupeKey) {
    [notification, created] = await Notification.findOrCreate({
      where: { userId, dedupeKey },
      defaults: { userId, title, body, data, dedupeKey },
    });
  } else {
    notification = await Notification.create({ userId, title, body, data });
  }
  if (!created) return notification;
  try {
    emitNotification(userId, notification);
  } catch (_) {
    // Socket delivery is best-effort; persistence remains authoritative.
  }
  let devices = [];
  try {
    devices = await DeviceToken.findAll({
      where: { userId },
      attributes: ['id', 'token'],
    });
  } catch (_) {
    return notification;
  }

  for (const batch of chunks(devices, 500)) {
    try {
      const result = await firebase.messaging().sendEachForMulticast({
        tokens: batch.map((device) => device.token),
        notification: { title, body },
        data: Object.fromEntries(Object.entries({
          ...data,
          notificationId: notification.id,
          createdAt: notification.createdAt || new Date().toISOString(),
        }).map(([key, value]) => [key, String(value)])),
      });
      const invalidIds = result.responses
        .map((response, index) => response.success ? null
          : INVALID_TOKEN_CODES.has(response.error?.code) ? batch[index].id : null)
        .filter(Boolean);
      if (invalidIds.length) {
        await DeviceToken.destroy({ where: { id: invalidIds } });
      }
    } catch (_) {
      // Persistence is authoritative; a transient FCM failure does not undo it.
    }
  }

  return notification;
}

async function createForFirebaseUser(firebaseUid, payload) {
  const userId = await findOwnerId(firebaseUid);
  if (!userId) return null;
  return createForUser(userId, payload);
}

module.exports = { createForUser, createForFirebaseUser };
