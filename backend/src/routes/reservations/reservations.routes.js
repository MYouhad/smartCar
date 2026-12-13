const express = require('express');

const authenticate = require('../../middlewares/auth.middleware');
const validate = require('../../middlewares/validate.middleware');
const schemas = require('../../validators/reservations/reservations.validator');
const asyncHandler = require('../../utils/async-handler');
const controller = require('../../controllers/reservations/reservations.controller');

const router = express.Router();

router.use((_req, res, next) => {
  res.set('Cache-Control', 'no-store');
  next();
});
router.use(authenticate);

const Joi = require('joi');
const refresh = Joi.object({ knownPhotos: Joi.array().items(Joi.string().guid()).max(6) });
const match = require('../../services/reservations/matching');
const matchId = validate(schemas.idParam, 'params');
router.post('/matching/:id/preview', matchId,
  validate(Joi.object({ offerId: Joi.string().guid().required() }).required()),
  asyncHandler(async (req, res) => res.json(await match.preview(req.user.uid, req.params.id, req.body.offerId))));
router.put('/matching/:id', matchId, validate(require('../../validators/reservations/match')),
  asyncHandler(async (req, res) => res.json(await match.submit(req.user.uid, req.params.id, req.body))));
for (const action of ['refresh', 'cancel']) {
  router.post('/matching/:id/' + action, matchId, validate(action === 'refresh' ? refresh : schemas.emptyAction),
    asyncHandler(async (req, res) => res.json(await match.sync(req.user.uid, req.params.id, action, req.body?.knownPhotos))));
}
router.post('/', validate(schemas.create), asyncHandler(controller.create));
router.get('/me', asyncHandler(controller.listMine));
router.get('/driver/requests', asyncHandler(controller.listDriverRequests));
router.get('/driver/incoming', asyncHandler(controller.listIncoming));
router.get('/:id', validate(schemas.idParam, 'params'), asyncHandler(controller.get));
router.patch('/:id/cancel', validate(schemas.emptyAction), asyncHandler(controller.cancel));
router.patch('/:id/accept', validate(schemas.emptyAction), asyncHandler(controller.accept));
router.patch('/:id/reject', validate(schemas.reject), asyncHandler(controller.reject));

for (const action of ['quote', 'confirm']) {
  router.patch('/:id/' + action, validate(schemas.idParam, 'params'), validate(action === 'quote' ? schemas.quote : schemas.price),
    asyncHandler(async (req, res) => {
      const service = require('../../services/reservations/reservations.service');
      res.json(await service.respond(req.user.uid, req.params.id, req.body.price, action === 'confirm', req.body.location));
    }));
}

const repository = require('../../repositories/reservations/reservations.repository');


router.patch('/:id/fare', validate(schemas.idParam, 'params'), validate(schemas.revision),
  asyncHandler(async (req, res) => {
    const service = require('../../services/reservations/reservations.service');
    res.json(await service.reviseFare(req.user.uid, req.params.id, req.body.price, req.body.previous));
  }));

router.patch('/:id/report', validate(schemas.idParam, 'params'),
  validate(Joi.object({ message: Joi.string().trim().min(1).max(1000).required() }).required()),
  asyncHandler(async (req, res) => {
    const saved = await repository.transaction(async transaction => {
      const userId = await repository.resolveUserId(req.user.uid, transaction);
      const { booking } = await repository.findTripAndBookingForUpdate(req.params.id, transaction);
      if (!booking || booking.passengerId !== userId || booking.passengerReport) return false;
      await booking.update({ passengerReport: req.body.message }, { transaction });
      return true;
    });
    res.status(saved ? 200 : 409).json({ saved });
  }));

router.patch('/:id/approach', validate(schemas.idParam, 'params'),
  validate(Joi.object({
    latitude: Joi.number().min(-90).max(90).required(),
    longitude: Joi.number().min(-180).max(180).required(),
    arrived: Joi.boolean().default(false),
  }).required()), asyncHandler(async (req, res) => {
    const saved = await repository.transaction(async transaction => {
      const driverId = await repository.resolveUserId(req.user.uid, transaction);
      const { trip, booking } = await repository.findTripAndBookingForUpdate(req.params.id, transaction);
      if (!trip || trip.driverId !== driverId || booking?.status !== 'CONFIRMED' ||
          trip.status !== 'published') return false;
      const { latitude, longitude, arrived } = req.body;
      await require('../../models/live-trip-location').upsert({
        tripId: trip.id, latitude, longitude, updatedAt: new Date(),
      }, { transaction });
      if (arrived && !booking.arrivedAt) {
        await booking.update({ arrivedAt: new Date() }, { transaction });
        require('../../services/reservations/ride-notifications')(
          transaction, booking.passengerId, booking.id, 'arrival');
      }
      return true;
    });
    res.status(saved ? 200 : 409).json({ saved });
  }));

module.exports = router;
