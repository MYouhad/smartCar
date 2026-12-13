const messages = {
  request_driver_confirmed: ['Reservation confirmed', 'Your passenger ride is confirmed. View the route and passenger in My Trips.'],
  request_accepted: ['Ride request accepted', 'A driver accepted your request. Open My ride requests or My Rides for details.'],
  request: ['New passenger offer', 'Review the proposed fare in your requests.'],
  quote: ['Driver offer received', 'Compare replies in your reservations.'],
  confirmed: ['Passenger confirmed', 'Your passenger accepted the fare.'],
  arrival: ['Driver has arrived', 'Your driver reported arrival at the pickup point.'],
  in_progress: ['Trip started', 'Open your reservation to track your ride.'],
  completed: ['Trip completed', 'You can now review your driver.'],
};

module.exports = function notifyAfterCommit(transaction, userId, reservationId, event) {
  transaction?.afterCommit?.(() => {
    const [title, body] = messages[event];
    Promise.resolve().then(() =>
      require('../notifications/push-notification.service').createForUser(userId, {
        title, body, data: { reservationId, event }, dedupeKey: 'ride:' + event + ':' + reservationId,
      })).catch(error => console.warn('Ride notification delivery failed', error.name));
  });
};
