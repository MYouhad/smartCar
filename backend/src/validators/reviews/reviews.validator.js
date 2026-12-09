const Joi = require('joi');

const create = Joi.object({
  tripId: Joi.string().trim().required(),
  rating: Joi.number().integer().min(1).max(5).required(),
  comment: Joi.string().trim().max(1000).allow('', null).default(null),
}).required().unknown(false);

module.exports = { create };
