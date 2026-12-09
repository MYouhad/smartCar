const { attachLiveTripLocationSockets } = require('./live-trip-location/live-trip-location.socket');
const { installMessagingPushIntegration } = require('./notifications/messaging-push.integration');
const { attachNotificationSockets, setNotificationSocketServer } = require('./notifications/notification.socket');

const installed = new WeakSet();

function installDev4Integrations(io) {
  if (!io || (typeof io !== 'object' && typeof io !== 'function')) {
    throw new TypeError('A Socket.IO server instance is required');
  }
  if (installed.has(io)) return false;
  attachLiveTripLocationSockets(io);
  attachNotificationSockets(io);
  setNotificationSocketServer(io);
  installMessagingPushIntegration();
  installed.add(io);
  return true;
}

module.exports = { installDev4Integrations };
