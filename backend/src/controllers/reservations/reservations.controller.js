const service = require('../../services/reservations/reservations.service');

async function create(req, res) {
  const reservation = await service.create(req.user.uid, req.body);
  return res.status(201).json(reservation);
}

async function listMine(req, res) {
  return res.json(await service.listMine(req.user.uid));
}

async function listIncoming(req, res) {
  return res.json(await service.listIncoming(req.user.uid));
}

async function get(req, res) {
  const reservation = await service.get(req.user.uid, req.params.id);
  if (!reservation) return res.status(404).json({ error: 'Reservation not found' });
  return res.json(reservation);
}

async function cancel(req, res) {
  return res.json(await service.cancel(req.user.uid, req.params.id));
}

async function accept(req, res) {
  return res.json(await service.accept(req.user.uid, req.params.id));
}

async function reject(req, res) {
  return res.json(await service.reject(req.user.uid, req.params.id, req.body.reason));
}

module.exports = { create, listMine, listIncoming, get, cancel, accept, reject };
