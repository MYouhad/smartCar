const Joi = require('joi');

const uuid = Joi.string().trim().guid({ version: ['uuidv4', 'uuidv1'] });

const create = Joi.object({
  tripId: uuid.required(),
  revieweeId: uuid.required(),
  rating: Joi.number().integer().min(1).max(5).required(),
  comment: Joi.string().trim().max(1000).allow('').default(''),
}).unknown(false);

const tripIdParam = Joi.object({ tripId: uuid.required() }).unknown(false);
const userIdParam = Joi.object({ userId: uuid.required() }).unknown(false);

module.exports = { create, tripIdParam, userIdParam };
