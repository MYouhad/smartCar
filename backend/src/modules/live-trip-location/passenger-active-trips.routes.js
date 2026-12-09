const express = require('express');
const authenticate = require('../../middlewares/auth.middleware');
const asyncHandler = require('../../utils/async-handler');
const repository = require('./passenger-active-trips.repository');

const router = express.Router();
router.get('/', authenticate, asyncHandler(async (req, res) => {
  const trips = await repository.listActiveBookings(req.user.uid);
  if (trips === null) return res.status(404).json({ error: 'SmartCar user profile not found' });
  return res.json({ trips });
}));

module.exports = router;
