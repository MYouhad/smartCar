const express = require('express');
const Joi = require('joi');
const { Op } = require('sequelize');
const authenticate = require('../middlewares/auth.middleware');
const validate = require('../middlewares/validate.middleware');
const asyncHandler = require('../utils/async-handler');
const { create: tripSchema } = require('../validators/trips/trips.validator');
const RideRequest = require('../models/ride-request');
const { User } = require('../services/authentication/authentication.service');
const reservations = require('../repositories/reservations/reservations.repository');
const { publishRequestedRide } = require('../services/trips/trips.service');

const router = express.Router();
const createSchema = tripSchema.keys({
  vehicleId: Joi.forbidden(),
  origin: Joi.string().trim().max(255).required(),
  destination: Joi.string().trim().max(255).required(),
  contributionDh: Joi.number().integer().min(0).max(40).required(),
});
const acceptSchema = Joi.object({ vehicleId: Joi.string().guid().required() }).required();

function fail(statusCode, publicMessage) {
  throw Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

function serialize(request) {
  const { id, origin, destination, departureAt, seats, contributionDh, passenger } = request;
  return { id, origin, destination, departureAt, seats,
    contributionDh: Number(contributionDh), passengerName: passenger?.fullName };
}

async function requireDriver(uid, transaction) {
  const id = await reservations.resolveVerifiedUserId(uid, transaction);
  const driver = await User.findByPk(id, { transaction, attributes: ['role'] });
  if (driver?.role !== 'DRIVER') fail(403, 'Activate Driver mode first');
  return id;
}

router.use((_req, res, next) => { res.set('Cache-Control', 'no-store'); next(); });
router.use(authenticate);

router.post('/', validate(createSchema), asyncHandler(async (req, res) => {
  const passengerId = await reservations.resolveVerifiedUserId(req.user.uid);
  const details = req.body;
  if (details.origin.toLowerCase() === details.destination.toLowerCase()) {
    fail(400, 'Origin and destination must be different');
  }
  if (Date.parse(details.departureAt) <= Date.now()) fail(400, 'Departure must be in the future');
  const request = await RideRequest.create({ ...details, passengerId });
  res.status(201).json(serialize(request));
}));

router.get('/', asyncHandler(async (req, res) => {
  const driverId = await requireDriver(req.user.uid);
  const requests = await RideRequest.findAll({
    where: { acceptedTripId: null, departureAt: { [Op.gt]: new Date() }, passengerId: { [Op.ne]: driverId } },
    include: [{ model: User, as: 'passenger', attributes: ['fullName'], required: true,
      where: { universityVerified: true, status: { [Op.ne]: 'SUSPENDED' } } }],
    order: [['departureAt', 'ASC'], ['id', 'ASC']],
    limit: 50,
  });
  res.json(requests.map(serialize));
}));

router.post('/:id/accept', validate(acceptSchema), asyncHandler(async (req, res) => {
  const result = await reservations.transaction(async (transaction) => {
    const driverId = await requireDriver(req.user.uid, transaction);
    const request = await RideRequest.findByPk(req.params.id, { transaction, lock: transaction.LOCK.UPDATE });
    if (!request) fail(404, 'Ride request not found');
    if (request.passengerId === driverId) fail(403, 'You cannot accept your own ride request');
    if (request.acceptedTripId || Date.parse(request.departureAt) <= Date.now()) {
      fail(409, 'This ride request is no longer available');
    }
    const passenger = await User.findByPk(request.passengerId, { transaction, lock: transaction.LOCK.UPDATE });
    if (!passenger?.universityVerified || passenger.status === 'SUSPENDED') {
      fail(409, 'This passenger is no longer eligible for the ride');
    }
    const trip = await publishRequestedRide(req.user.uid, {
      origin: request.origin,
      destination: request.destination,
      departureAt: request.departureAt,
      seats: request.seats,
      contributionDh: Number(request.contributionDh),
      vehicleId: req.body.vehicleId,
    }, transaction);
    const reservation = await reservations.createBooking({
      tripId: trip.id, passengerId: request.passengerId, seatsBooked: request.seats,
      offeredPrice: request.contributionDh, acceptedPrice: request.contributionDh,
    }, transaction, 'CONFIRMED');
    await request.update({ acceptedTripId: trip.id }, { transaction });
    return { tripId: trip.id, reservationId: reservation.id };
  });
  res.status(201).json(result);
}));

module.exports = router;
