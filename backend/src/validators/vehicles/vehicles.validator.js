const Joi = require('joi');
const { requiredVehicleDocuments, vehicleDocumentKinds } = require('../../models/vehicle-document-kinds');

const maxImageBytes = 2 * 1024 * 1024;
const platePattern = /^(\d{1,5})\s*(?:\|\s*)?([A-Za-z]|(?=\p{L})[\u0600-\u06ff])\s*(?:\|\s*)?(\d{1,2})$/u;

const fields = Joi.object({
  make: Joi.string().trim().max(255),
  model: Joi.string().trim().max(255),
  color: Joi.string().trim().max(255),
  year: Joi.number().integer().min(1900).max(new Date().getFullYear() + 1).allow(null),
  registrationNumber: Joi.string().trim().custom((value, helpers) => {
    const match = value.match(platePattern);
    if (!match) {
      return helpers.message({ custom: 'Invalid Moroccan registration number' });
    }
    const [, serial, letter, province] = match;
    return `${serial} | ${letter.toUpperCase()} | ${province}`;
  }),
  passengerCapacity: Joi.number().integer().min(1).max(4294967295),
  vehicleType: Joi.string().valid('CAR', 'MOTORCYCLE'),
  fuelType: Joi.string().valid('DIESEL', 'ESSENCE'),
  photo: Joi.binary().strict().min(1).max(maxImageBytes),
  registrationPhoto: Joi.binary().strict().min(1).max(maxImageBytes),
}).unknown(false).custom((value, helpers) => {
  if (value.vehicleType === 'MOTORCYCLE' && value.fuelType === 'DIESEL') {
    return helpers.message({ custom: 'Motorcycles must use the essence profile.' });
  }
  return value;
});

const documentImages = Object.fromEntries(vehicleDocumentKinds.map((kind) => [
  kind, Joi.binary().strict().min(1).max(maxImageBytes),
]));

const create = fields.keys(documentImages).fork(
  ['make', 'model', 'color', 'registrationNumber', 'passengerCapacity', 'vehicleType', 'fuelType'],
  (field) => field.required(),
).and(...requiredVehicleDocuments)
  .with('technicalInspection', 'registrationFront')
  .without('registrationFront', 'registrationPhoto');

const update = fields.keys({
  removePhoto: Joi.boolean().valid(true),
  removeRegistrationPhoto: Joi.boolean().valid(true),
}).oxor('photo', 'removePhoto')
  .oxor('registrationPhoto', 'removeRegistrationPhoto')
  .min(1);

module.exports = { create, update, maxImageBytes };
