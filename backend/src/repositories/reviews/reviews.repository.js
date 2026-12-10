const { Op } = require('sequelize');
const sequelize = require('../../config/database');
const Review = require('../../models/review');
const Trip = require('../../models/trip');
const Booking = require('../../models/booking');
const { User } = require('../../services/authentication/authentication.service');
const { requireOwnerId } = require('../driver-owner');

function reviewError(statusCode, publicMessage) {
  return Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

function serializeReview(review) {
  const reviewer = review.reviewer;
  const reviewee = review.reviewee;
  return {
    id: review.id,
    tripId: review.tripId,
    reviewerId: review.reviewerId,
    revieweeId: review.revieweeId,
    rating: review.rating,
    comment: review.comment || null,
    createdAt: review.createdAt?.toISOString?.() || null,
    updatedAt: review.updatedAt?.toISOString?.() || null,
    reviewer: reviewer ? {
      id: reviewer.id,
      fullName: reviewer.fullName,
      universityVerified: reviewer.universityVerified === true,
    } : null,
    reviewee: reviewee ? {
      id: reviewee.id,
      fullName: reviewee.fullName,
      universityVerified: reviewee.universityVerified === true,
    } : null,
  };
}

async function create(firebaseUid, body) {
  return sequelize.transaction(async (transaction) => {
    const reviewerId = await requireOwnerId(firebaseUid, transaction);
    const trip = await Trip.findByPk(body.tripId, { transaction, lock: transaction.LOCK.UPDATE });
    if (!trip) throw reviewError(404, 'Trip not found');
    if (trip.status !== 'completed') throw reviewError(409, 'Reviews are allowed only for completed trips');
    if (body.revieweeId === reviewerId) throw reviewError(400, 'You cannot review yourself');

    let eligible = false;

    if (trip.driverId === reviewerId) {
      const passengerBooking = await Booking.findOne({
        where: { tripId: trip.id, passengerId: body.revieweeId, status: { [Op.in]: ['CONFIRMED', 'COMPLETED'] } },
        transaction,
      });
      eligible = Boolean(passengerBooking);
    } else {
      const passengerBooking = await Booking.findOne({
        where: { tripId: trip.id, passengerId: reviewerId, status: { [Op.in]: ['CONFIRMED', 'COMPLETED'] } },
        transaction,
      });
      eligible = Boolean(passengerBooking) && body.revieweeId === trip.driverId;
    }

    if (!eligible) throw reviewError(403, 'You are not authorized to review this participant');

    const duplicate = await Review.findOne({
      where: { tripId: trip.id, reviewerId, revieweeId: body.revieweeId },
      transaction,
      lock: transaction.LOCK.UPDATE,
    });
    if (duplicate) throw reviewError(409, 'You have already reviewed this participant');

    const review = await Review.create({
      tripId: trip.id,
      reviewerId,
      revieweeId: body.revieweeId,
      rating: body.rating,
      comment: body.comment || null,
    }, { transaction });

    return serializeReview(await Review.findByPk(review.id, {
      transaction,
      include: [
        { model: User, as: 'reviewer', attributes: ['id', 'fullName', 'universityVerified'] },
        { model: User, as: 'reviewee', attributes: ['id', 'fullName', 'universityVerified'] },
      ],
    }));
  });
}

async function listByTrip(tripId) {
  const trip = await Trip.findByPk(tripId, { attributes: ['id'] });
  if (!trip) return null;
  const reviews = await Review.findAll({
    where: { tripId },
    include: [
      { model: User, as: 'reviewer', attributes: ['id', 'fullName', 'universityVerified'] },
      { model: User, as: 'reviewee', attributes: ['id', 'fullName', 'universityVerified'] },
    ],
    order: [['createdAt', 'DESC']],
  });
  return reviews.map(serializeReview);
}

async function listByUser(userId) {
  const user = await User.findByPk(userId, { attributes: ['id'] });
  if (!user) return null;
  const reviews = await Review.findAll({
    where: { revieweeId: userId },
    include: [
      { model: User, as: 'reviewer', attributes: ['id', 'fullName', 'universityVerified'] },
      { model: User, as: 'reviewee', attributes: ['id', 'fullName', 'universityVerified'] },
    ],
    order: [['createdAt', 'DESC']],
  });
  return reviews.map(serializeReview);
}

async function summaryForUser(userId) {
  const user = await User.findByPk(userId, { attributes: ['id', 'fullName', 'universityVerified'] });
  if (!user) return null;
  const reviews = await Review.findAll({ where: { revieweeId: userId }, attributes: ['rating'] });
  const count = reviews.length;
  const average = count
    ? Number((reviews.reduce((total, review) => total + review.rating, 0) / count).toFixed(1))
    : 0;
  return {
    user: {
      id: user.id,
      fullName: user.fullName,
      universityVerified: user.universityVerified === true,
    },
    averageRating: average,
    reviewCount: count,
  };
}

async function meSummary(firebaseUid) {
  const userId = await requireOwnerId(firebaseUid);
  return summaryForUser(userId);
}

module.exports = { create, listByTrip, listByUser, summaryForUser, meSummary };
