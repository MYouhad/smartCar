const { searchQuery } = require('../../validators/trips/trip_search.validator');
const tripSearchService = require('../../services/trips/trip_search.service');

async function search(req, res) {
  const { error, value } = searchQuery.validate(req.query, { abortEarly: false, convert: true });
  if (error) {
    return res.status(400).json({ error: error.details.map((detail) => detail.message) });
  }
  const trips = await tripSearchService.search(req.user.uid, value);
  return res.json(trips);
}

async function details(req, res) {
  const trip = await tripSearchService.getDetails(req.user.uid, req.params.id);
  return res.json(trip);
}

module.exports = { search, details };
