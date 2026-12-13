const router = require('express').Router();
const Joi = require('joi');
const authenticate = require('../../middlewares/auth.middleware');
const validate = require('../../middlewares/validate.middleware');
const asyncHandler = require('../../utils/async-handler');
const service = require('../../services/reservations/open-requests');
const itinerary = require('../../validators/reservations/match');
const { idParam } = require('../../validators/reservations/reservations.validator');

router.use(authenticate, (_req, res, next) => { res.set('Cache-Control', 'no-store'); next(); });
const id = validate(idParam, 'params');
const endpoint = handler => asyncHandler(async (req, res) => {
  res.json(await handler(req.user.uid, req.params.id, req.body));
});
const uuid = Joi.string().guid().required();
const price = Joi.number().strict().precision(2).min(.01).max(999999).required();
router.get('/mine', endpoint(uid => service.list(uid, false)));
router.get('/available', endpoint(uid => service.list(uid, true)));
router.get('/:id', id, endpoint((uid, key) => service.get(uid, key, false)));
router.get('/:id/details', id, endpoint((uid, key) => service.get(uid, key, true)));
router.get('/:id/photo', id, endpoint(service.passengerPhoto));
router.put('/:id', id, validate(itinerary.keys({ departure: Joi.string().isoDate().required() })),
  endpoint(service.submit));
router.post('/:id/refresh', id, validate(Joi.object({ knownPhotos: Joi.array().items(Joi.string().guid()) })),
  endpoint((uid, key, body) => service.refresh(uid, key, body?.knownPhotos)));
const actions = {
  cancel: {}, accept: { vehicleId: uuid }, offer: { vehicleId: uuid, price },
  preview: { offerId: uuid }, reject: { offerId: uuid }, confirm: { offerId: uuid, price },
};
for (const [action, fields] of Object.entries(actions)) {
  router.post('/:id/' + action, id, validate(Joi.object(fields).required()),
    endpoint((uid, key, body) => service.decide(uid, key, action, body)));
}
module.exports = router;
