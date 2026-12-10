const service = require('../../services/reviews/reviews.service');

async function create(req, res) {
  const review = await service.create(req.user.uid, req.body);
  return res.status(201).json(review);
}

async function listByDriver(req, res) {
  const summary = await service.listByDriver(req.params.driverId);
  return res.json(summary);
}

async function listByUser(req, res) {
  const summary = await service.listByDriver(req.params.userId);
  return res.json(summary);
}

async function getMySummary(req, res) {
  const summary = await service.getMySummary(req.user.uid);
  return res.json(summary);
}

async function listByTrip(req, res) {
  const reviews = await service.listByTrip(req.params.tripId);
  return res.json(reviews);
}

async function listMine(req, res) {
  const reviews = await service.listMine(req.user.uid);
  return res.json(reviews);
}

module.exports = {
  create,
  listByDriver,
  listByUser,
  getMySummary,
  listByTrip,
  listMine,
};
