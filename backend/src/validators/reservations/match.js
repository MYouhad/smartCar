const Joi = require('joi');
const latitude = Joi.number().min(-90).max(90).required();
const longitude = Joi.number().min(-180).max(180).required();
const place = Joi.object({ latitude, longitude, name: Joi.string().trim().max(500).required() }).required();

module.exports = Joi.object({
  origin: place, destination: place,
  distanceKm: Joi.number().positive().required(),
  durationSeconds: Joi.number().positive().required(),
  durationMinutes: Joi.number().integer().min(0).required(),
  points: Joi.array().items(Joi.array().ordered(longitude, latitude).length(2)).min(2).max(150000).required(),
  departure: Joi.string().isoDate().optional(),
  seats: Joi.number().integer().min(1).max(4).required(),
  price: Joi.number().strict().precision(2).min(0.01).max(999999).required(),
}).required();
