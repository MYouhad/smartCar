const express = require('express');
const Joi = require('joi');
const authenticate = require('../../middlewares/auth.middleware');
const validate = require('../../middlewares/validate.middleware');
const asyncHandler = require('../../utils/async-handler');
const controller = require('./messaging.controller');

const router = express.Router();
router.use(authenticate);
router.get('/conversations', asyncHandler(controller.list));
router.get('/conversations/:id/messages', (req, res, next) => {
  const { error, value } = Joi.object({
    cursor: Joi.string().max(256),
    limit: Joi.number().integer().min(1).max(100),
  }).validate(req.query, { abortEarly: false, convert: true });
  if (error) return res.status(400).json({ error: error.details.map((detail) => detail.message) });
  req.query = value;
  return next();
}, asyncHandler(controller.messages));
router.post('/conversations/:id/read', asyncHandler(controller.markRead));
router.post('/conversations/:id/messages', validate(Joi.object({ text: Joi.string().trim().min(1).max(5000).required() })), asyncHandler(controller.send));
module.exports = router;
