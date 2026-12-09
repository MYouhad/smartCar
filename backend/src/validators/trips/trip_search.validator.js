const Joi = require('joi');

const datePattern = /^\d{4}-\d{2}-\d{2}$/;
const timePattern = /^([01]\d|2[0-3]):[0-5]\d$/;

const searchQuery = Joi.object({
  origin: Joi.string().trim().max(255).allow(''),
  destination: Joi.string().trim().max(255).allow(''),
  date: Joi.string().trim().pattern(datePattern).message('date must be in YYYY-MM-DD format').allow(''),
  timeFrom: Joi.string().trim().pattern(timePattern).message('timeFrom must be in HH:mm format').allow(''),
  timeTo: Joi.string().trim().pattern(timePattern).message('timeTo must be in HH:mm format').allow(''),
  maxPrice: Joi.number().min(0).max(1000),
  minSeats: Joi.number().integer().min(1).max(20).default(1),
  excludeMine: Joi.boolean().default(false),
}).unknown(false);

module.exports = { searchQuery };
