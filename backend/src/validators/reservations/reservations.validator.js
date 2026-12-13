const Joi = require('joi');

const uuid = Joi.string().trim().guid({ version: ['uuidv4', 'uuidv1'] });

const fare = Joi.number().strict().precision(2).min(0.01).max(999999);
const price = Joi.object({ price: fare.required() }).required().unknown(false);
const create = Joi.object({
  tripId: uuid.required(),
  offered_price: Joi.forbidden(),
  alternatives: Joi.array().items(uuid.required()).unique().max(5),
  seatsBooked: Joi.number().integer().min(1).max(4294967295).default(1),
  pickup_latitude: Joi.number().min(-90).max(90).allow(null),
  pickup_longitude: Joi.number().min(-180).max(180).allow(null),
  pickup_address: Joi.string().trim().max(500).allow('', null),
  pickupLatitude: Joi.number().min(-90).max(90).allow(null),
  pickupLongitude: Joi.number().min(-180).max(180).allow(null),
  pickupAddress: Joi.string().trim().max(500).allow('', null),
  destination_latitude: Joi.number().min(-90).max(90).allow(null),
  destination_longitude: Joi.number().min(-180).max(180).allow(null),
  destination_address: Joi.string().trim().max(500).allow('', null),
  destinationLatitude: Joi.number().min(-90).max(90).allow(null),
  destinationLongitude: Joi.number().min(-180).max(180).allow(null),
  destinationAddress: Joi.string().trim().max(500).allow('', null),
}).required().unknown(false);

const idParam = Joi.object({ id: uuid.required() }).unknown(false);
const emptyAction = Joi.object({}).unknown(false);

const listPassengerQuery = Joi.object({
  scope: Joi.string().valid('upcoming', 'history', 'all').default('all'),
}).unknown(false);

const listDriverQuery = Joi.object({
  status: Joi.string().valid('PENDING', 'CONFIRMED', 'REJECTED', 'CANCELLED', 'COMPLETED'),
  tripId: uuid,
}).unknown(false);

const reject = Joi.object({
  reason: Joi.string().trim().max(500).allow('').default(''),
}).unknown(false);

module.exports = {
  price,
  quote: price.keys({ location: Joi.object({
    latitude: Joi.number().min(-90).max(90).required(),
    longitude: Joi.number().min(-180).max(180).required(),
  }) }),
  revision: price.keys({ previous: fare.required() }),
  create,
  idParam,
  emptyAction,
  listPassengerQuery,
  listDriverQuery,
  reject,
};
