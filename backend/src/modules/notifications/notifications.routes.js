const express = require('express');
const Joi = require('joi');
const authenticate = require('../../middlewares/auth.middleware');
const validate = require('../../middlewares/validate.middleware');
const asyncHandler = require('../../utils/async-handler');
const controller = require('./notifications.controller');

const router = express.Router();
const notificationListQuery = Joi.object({
  limit: Joi.number().integer().min(1).max(50).default(20),
  cursor: Joi.string().trim().min(1).max(256).optional(),
}).unknown(false);

function validateNotificationListQuery(req, res, next) {
  const { error, value } = notificationListQuery.validate(req.query, {
    abortEarly: false,
    convert: true,
  });
  if (error) {
    return res.status(400).json({
      error: error.details.map((detail) => detail.message),
    });
  }
  req.notificationListQuery = value;
  return next();
}

router.use(authenticate);
router.get('/', validateNotificationListQuery, asyncHandler(controller.list));
router.post('/device-tokens', validate(Joi.object({
  token: Joi.string().trim().min(1).max(512).required(),
  platform: Joi.string().valid('android', 'ios', 'web').optional(),
})), asyncHandler(controller.registerToken));
router.delete('/device-tokens', validate(Joi.object({
  token: Joi.string().trim().min(1).max(512).required(),
})), asyncHandler(controller.unregisterToken));
router.patch('/:id/read', asyncHandler(controller.markRead));
module.exports = router;
