const express = require('express');
const authenticate = require('../../middlewares/auth.middleware');
const validate = require('../../middlewares/validate.middleware');
const asyncHandler = require('../../utils/async-handler');
const schemas = require('../../validators/reservations/reservations.validator');
const controller = require('../../controllers/reservations/reservations.controller');

const router = express.Router();

router.use((_req, res, next) => {
  res.set('Cache-Control', 'no-store');
  next();
});
router.use(authenticate);

router.post('/', validate(schemas.create), asyncHandler(controller.create));
router.get('/me', asyncHandler(controller.listMine));
router.get('/driver/requests', asyncHandler(controller.listDriverRequests));
router.get('/driver/incoming', asyncHandler(controller.listDriverRequests));
router.get('/:id', asyncHandler(controller.getById));
router.patch('/:id/accept', validate(schemas.emptyAction), asyncHandler(controller.accept));
router.patch('/:id/reject', validate(schemas.emptyAction), asyncHandler(controller.reject));
router.patch('/:id/cancel', validate(schemas.emptyAction), asyncHandler(controller.cancel));

module.exports = router;
