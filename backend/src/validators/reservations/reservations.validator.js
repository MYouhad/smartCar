const Joi = require('joi');

const uuid = Joi.string().trim().guid({ version: ['uuidv4', 'uuidv1'] });

const create = Joi.object({
  tripId: uuid.required(),
  seatsBooked: Joi.number().integer().min(1).max(4294967295).required(),
}).unknown(false);

const idParam = Joi.object({ id: uuid.required() }).unknown(false);
const emptyAction = Joi.object({}).unknown(false);

const reject = Joi.object({
  reason: Joi.string().trim().max(500).allow('').default(''),
}).unknown(false);

module.exports = { create, idParam, emptyAction, reject };
