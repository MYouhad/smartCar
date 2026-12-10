const express = require('express');

const authenticate = require('../../middlewares/auth.middleware');
const validate = require('../../middlewares/validate.middleware');
const schemas = require('../../validators/reviews/reviews.validator');
const asyncHandler = require('../../utils/async-handler');
const controller = require('../../controllers/reviews/reviews.controller');

const router = express.Router();

router.use(authenticate);
router.post('/', validate(schemas.create), asyncHandler(controller.create));
router.get('/trip/:tripId', validate(schemas.tripIdParam, 'params'), asyncHandler(controller.listByTrip));
router.get('/me/summary', asyncHandler(controller.meSummary));
router.get('/user/:userId', validate(schemas.userIdParam, 'params'), asyncHandler(controller.listByUser));
router.get('/user/:userId/summary', validate(schemas.userIdParam, 'params'), asyncHandler(controller.summaryForUser));

module.exports = router;
