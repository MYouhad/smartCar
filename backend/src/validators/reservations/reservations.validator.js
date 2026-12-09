const Joi = require('joi');

const create = Joi.object({
  tripId: Joi.string().trim().required(),
  seatsBooked: Joi.number().integer().min(1).max(20).default(1),
}).required().unknown(false);

const emptyAction = Joi.object({}).unknown(false);

const listPassengerQuery = Joi.object({
  scope: Joi.string().valid('upcoming', 'history', 'all').default('all'),
}).unknown(false);

const listDriverQuery = Joi.object({
  status: Joi.string().valid('PENDING', 'CONFIRMED', 'REJECTED', 'CANCELLED', 'COMPLETED'),
  tripId: Joi.string().trim(),
}).unknown(false);

module.exports = {
  create,
  emptyAction,
  listPassengerQuery,
  listDriverQuery,
};
