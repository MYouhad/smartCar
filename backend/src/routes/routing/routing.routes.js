const express = require('express');
const Joi = require('joi');
const authenticate = require('../../middlewares/auth.middleware');
const validate = require('../../middlewares/validate.middleware');
const asyncHandler = require('../../utils/async-handler');
const routing = require('../../services/routing/routing.service');

const coordinates = Joi.number().required();
const query = Joi.object({
  startLat: coordinates.min(-90).max(90),
  startLng: coordinates.min(-180).max(180),
  endLat: coordinates.min(-90).max(90),
  endLng: coordinates.min(-180).max(180),
}).unknown(false);
const router = express.Router();
router.use(authenticate);
router.get('/directions', validate(query, 'query'), asyncHandler(async (req, res) => {
  const route = await routing.directions(req.query);
  return res.json({ success: true, route });
}));
module.exports = router;
