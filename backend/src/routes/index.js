const express = require('express');

const router = express.Router();
router.get('/health', (req, res) => res.json({ status: 'ok', service: 'smartcar-api' }));
router.use('/auth', require('./authentication/authentication.routes'));
router.use('/verification', require('../modules/university-verification/verification.routes'));
router.use('/admin', require('../modules/admin/admin.routes'));

router.use('/vehicles', require('./vehicles/vehicles.routes'));
router.use('/trips', require('./trips/trips.routes'));
router.use('/ride-requests', require('./ride-requests.routes'));
router.use('/routes', require('./routing/routing.routes'));
router.use('/reservations', require('./reservations/reservations.routes'));
router.use('/reviews', require('./reviews/reviews.routes'));
router.use('/messaging', require('../modules/messaging/messaging.routes'));
router.use('/notifications', require('../modules/notifications/notifications.routes'));
router.use('/live-trips/active-bookings', require('../modules/live-trip-location/passenger-active-trips.routes'));

module.exports = router;
