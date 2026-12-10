const Conversation = require('../../models/conversation');
const Booking = require('../../models/booking');
const Trip = require('../../models/trip');
const pushNotifications = require('../../services/notifications/push-notification.service');
const { registerMessagePersistedHook } = require('../messaging/message-persisted-hooks');

async function notifyMessageRecipient(message) {
  const conversation = await Conversation.findByPk(message.conversationId, {
    include: [{ model: Booking, as: 'booking', where: { status: 'CONFIRMED' }, include: [{ model: Trip, as: 'trip' }] }],
  });
  const booking = conversation?.booking;
  if (!booking) return;
  const passengerId = booking.passengerId;
  const driverId = booking.trip?.driverId;
  const recipientUserId = message.senderId === passengerId ? driverId
    : message.senderId === driverId ? passengerId : null;
  if (!recipientUserId || recipientUserId === message.senderId) return;
  await pushNotifications.createForUser(recipientUserId, {
    title: 'New message', body: message.text,
    data: { conversationId: message.conversationId, messageId: message.id },
    dedupeKey: `message:${message.id}`,
  });
}

function installMessagingPushIntegration() {
  return registerMessagePersistedHook(notifyMessageRecipient);
}

module.exports = { installMessagingPushIntegration, notifyMessageRecipient };
