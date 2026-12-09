const { findOwnerId } = require('../../repositories/driver-owner');

const roomFor = (userId) => `notifications:user:${userId}`;
const servers = new WeakSet();
let activeServer = null;

function setNotificationSocketServer(io) {
  activeServer = io;
}

function attachNotificationSockets(io) {
  if (servers.has(io)) return false;
  servers.add(io);
  io.on('connection', async (socket) => {
    const firebaseUid = socket.data?.firebaseUid;
    if (typeof firebaseUid !== 'string' || !firebaseUid) return;
    try {
      const userId = await findOwnerId(firebaseUid);
      if (userId) {
        await socket.join(roomFor(userId));
      }
    } catch (_) {
      // The socket remains authenticated, but receives no user-scoped events.
    }
  });
  return true;
}

function emitNotification(userId, notification, io = activeServer) {
  if (!io || !notification) return false;
  const event = {
    id: String(notification.id),
    title: notification.title,
    body: notification.body,
    data: notification.data || {},
    createdAt: notification.createdAt,
    readAt: notification.readAt || null,
  };
  io.to(roomFor(userId)).emit('notification:new', event);
  return true;
}

module.exports = { attachNotificationSockets, emitNotification, roomFor, setNotificationSocketServer };
