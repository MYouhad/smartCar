jest.mock('../src/modules/live-trip-location/live-trip-location.socket', () => ({
  attachLiveTripLocationSockets: jest.fn(),
}));
jest.mock('../src/modules/notifications/notification.socket', () => ({
  attachNotificationSockets: jest.fn(),
  setNotificationSocketServer: jest.fn(),
}));
jest.mock('../src/modules/notifications/messaging-push.integration', () => ({
  installMessagingPushIntegration: jest.fn(),
}));

const { attachLiveTripLocationSockets } = require('../src/modules/live-trip-location/live-trip-location.socket');
const { installMessagingPushIntegration } = require('../src/modules/notifications/messaging-push.integration');
const { attachNotificationSockets, setNotificationSocketServer } = require('../src/modules/notifications/notification.socket');
const { installDev4Integrations } = require('../src/modules/dev4-integrations');

test('installs GPS and messaging push integrations once per Socket.IO server', () => {
  const io = {};
  expect(installDev4Integrations(io)).toBe(true);
  expect(installDev4Integrations(io)).toBe(false);
  expect(attachLiveTripLocationSockets).toHaveBeenCalledTimes(1);
  expect(attachLiveTripLocationSockets).toHaveBeenCalledWith(io);
  expect(installMessagingPushIntegration).toHaveBeenCalledTimes(1);
  expect(attachNotificationSockets).toHaveBeenCalledTimes(1);
  expect(setNotificationSocketServer).toHaveBeenCalledTimes(1);
  expect(setNotificationSocketServer).toHaveBeenCalledWith(io);
});

test('rejects missing Socket.IO server', () => {
  expect(() => installDev4Integrations(null)).toThrow(TypeError);
});
