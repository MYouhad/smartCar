const service = require('../../services/reservations/reservations.service');
const schemas = require('../../validators/reservations/reservations.validator');

async function create(req, res) {
  const reservation = await service.create(req.user.uid, req.body);
  return res.status(201).json(reservation);
}

async function listMine(req, res) {
  const { error, value } = schemas.listPassengerQuery.validate(req.query, { abortEarly: false });
  if (error) {
    return res.status(400).json({ error: error.details.map((detail) => detail.message) });
  }
  const reservations = await service.listMine(req.user.uid, value.scope);
  return res.json(reservations);
}

async function getById(req, res) {
  const reservation = await service.getById(req.user.uid, req.params.id);
  return res.json(reservation);
}

async function listDriverRequests(req, res) {
  const { error, value } = schemas.listDriverQuery.validate(req.query, { abortEarly: false });
  if (error) {
    return res.status(400).json({ error: error.details.map((detail) => detail.message) });
  }
  const requests = await service.listDriverRequests(req.user.uid, value);
  return res.json(requests);
}

async function accept(req, res) {
  const reservation = await service.accept(req.user.uid, req.params.id);
  return res.status(200).json(reservation);
}

async function reject(req, res) {
  const reservation = await service.reject(req.user.uid, req.params.id);
  return res.status(200).json(reservation);
}

async function cancel(req, res) {
  const reservation = await service.cancel(req.user.uid, req.params.id);
  return res.status(200).json(reservation);
}

module.exports = {
  create,
  listMine,
  getById,
  listDriverRequests,
  accept,
  reject,
  cancel,
};
