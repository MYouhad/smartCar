const service = require('../../services/reviews/reviews.service');

async function create(req, res) {
  return res.status(201).json(await service.create(req.user.uid, req.body));
}

async function listByTrip(req, res) {
  const reviews = await service.listByTrip(req.params.tripId);
  if (reviews === null) return res.status(404).json({ error: 'Trip not found' });
  return res.json({ reviews });
}

async function listByUser(req, res) {
  const reviews = await service.listByUser(req.params.userId);
  if (reviews === null) return res.status(404).json({ error: 'User not found' });
  return res.json({ reviews });
}

async function meSummary(req, res) {
  const summary = await service.meSummary(req.user.uid);
  if (summary === null) return res.status(404).json({ error: 'User not found' });
  return res.json(summary);
}

async function summaryForUser(req, res) {
  const summary = await service.summaryForUser(req.params.userId);
  if (summary === null) return res.status(404).json({ error: 'User not found' });
  return res.json(summary);
}

module.exports = { create, listByTrip, listByUser, meSummary, summaryForUser };
