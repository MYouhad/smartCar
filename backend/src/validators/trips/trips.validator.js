const Joi = require('joi');

const departurePattern = /^(\d{4}-\d{2}-\d{2})T(?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:\.\d+)?)?(?:Z|[+-]\d{2}:\d{2})$/;

const fields = Joi.object({
  origin: Joi.string().trim().max(65535, 'utf8'),
  destination: Joi.string().trim().max(65535, 'utf8'),
  originLatitude: Joi.number().min(-90).max(90).allow(null),
  originLongitude: Joi.number().min(-180).max(180).allow(null),
  destinationLatitude: Joi.number().min(-90).max(90).allow(null),
  destinationLongitude: Joi.number().min(-180).max(180).allow(null),
  departureAt: Joi.string().trim().custom((value, helpers) => {
    const date = departurePattern.exec(value)?.[1];
    const departure = new Date(value);
    if (!date || !Number.isFinite(departure.getTime()) ||
        new Date(`${date}T00:00:00.000Z`).toISOString().slice(0, 10) !== date) {
      return helpers.message({ custom: 'departureAt must be a valid ISO 8601 date and time with an explicit time zone' });
    }
    return departure.toISOString();
  }),
  vehicleId: Joi.string().trim(),
  seats: Joi.number().integer().min(1).max(4294967295),
}).required().unknown(false);

const create = fields.fork(
  ['origin', 'destination', 'departureAt', 'vehicleId', 'seats'],
  (field) => field.required(),
);
const update = fields.min(1);

const emptyAction = Joi.object({}).unknown(false);

const search = Joi.object({
  originLatitude: Joi.number().min(-90).max(90),
  originLongitude: Joi.number().min(-180).max(180),
  destinationLatitude: Joi.number().min(-90).max(90),
  destinationLongitude: Joi.number().min(-180).max(180),
  departure: Joi.string().trim().max(255).allow(''),
  origin: Joi.string().trim().max(255).allow(''),
  destination: Joi.string().trim().max(255).allow(''),
  date: Joi.string().pattern(/^\d{4}-\d{2}-\d{2}$/).custom((value, helpers) => {
    const date = new Date(`${value}T00:00:00.000Z`);
    if (!Number.isFinite(date.getTime()) || date.toISOString().slice(0, 10) !== value) {
      return helpers.message({ custom: 'date must be a valid YYYY-MM-DD value' });
    }
    return value;
  }),
  time: Joi.string().pattern(/^([01]\d|2[0-3]):[0-5]\d$/),
  minPrice: Joi.number().integer().min(0),
  maxPrice: Joi.number().min(0),
  minSeats: Joi.number().integer().min(1).max(4294967295),
  smartMatch: Joi.boolean().default(true),
  sort: Joi.string().valid('smart', 'departure', 'price').default('smart'),
  page: Joi.number().integer().min(1).default(1),
  limit: Joi.number().integer().min(1).max(50).default(20),
}).and('originLatitude', 'originLongitude')
  .and('destinationLatitude', 'destinationLongitude')
  .unknown(false).custom((value, helpers) => {
  const departure = (value.departure || value.origin || '').trim().toLowerCase();
  const destination = (value.destination || '').trim().toLowerCase();
  if (value.originLatitude == null && value.destinationLatitude == null && departure && destination && departure === destination) {
    return helpers.message({ custom: 'departure and destination must be different' });
  }
  if (value.minPrice != null && value.maxPrice != null && value.minPrice > value.maxPrice) {
    return helpers.message({ custom: 'minPrice cannot exceed maxPrice' });
  }
  return value;
});

module.exports = { create, update, emptyAction, search };
