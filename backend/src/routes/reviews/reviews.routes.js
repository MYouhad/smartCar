const express = require('express');
const authenticate = require('../../middlewares/auth.middleware');
const validate = require('../../middlewares/validate.middleware');
const asyncHandler = require('../../utils/async-handler');
const schemas = require('../../validators/reviews/reviews.validator');
const controller = require('../../controllers/reviews/reviews.controller');

const router = express.Router();

router.use((_req, res, next) => {
  res.set('Cache-Control', 'no-store');
  next();
});
router.use(authenticate);

router.post('/', validate(schemas.create), asyncHandler(controller.create));
router.get('/me', asyncHandler(controller.listMine));
router.get('/me/summary', asyncHandler(controller.getMySummary));
router.get('/driver/:driverId', asyncHandler(controller.listByDriver));
router.get('/user/:userId', asyncHandler(controller.listByUser));
router.get('/user/:userId/summary', asyncHandler(controller.listByUser));
router.get('/trip/:tripId', asyncHandler(controller.listByTrip));

module.exports = router;
