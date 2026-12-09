const { Op } = require('sequelize');
const sequelize = require('../../config/database');
const Review = require('../../models/review');
const Booking = require('../../models/booking');
const Trip = require('../../models/trip');
const { User } = require('../../services/authentication/authentication.service');
const { findOwnerId, requireOwnerId } = require('../driver-owner');

function serializeReview(review) {
  const reviewer = review.reviewer || null;
  return {
    id: review.id,
    tripId: review.tripId,
    bookingId: review.bookingId ?? null,
    reviewerId: review.reviewerId,
    driverId: review.driverId,
    rating: Number(review.rating),
    comment: review.comment ?? null,
    reviewerName: reviewer?.fullName || 'Student',
    createdAt: review.createdAt instanceof Date ? review.createdAt.toISOString() : review.createdAt,
  };
}

function transaction(operation) {
  return sequelize.transaction(operation);
}

async function resolveUserId(firebaseUid, transactionHandle) {
  return requireOwnerId(firebaseUid, transactionHandle);
}

async function findOptionalUserId(firebaseUid) {
  return findOwnerId(firebaseUid);
}

async function findTrip(tripId, transactionHandle) {
  return Trip.findByPk(tripId, { transaction: transactionHandle });
}

async function findEligibleBooking(tripId, reviewerId, transactionHandle) {
  return Booking.findOne({
    where: {
      tripId,
      passengerId: reviewerId,
      status: { [Op.in]: ['CONFIRMED', 'COMPLETED'] },
    },
    transaction: transactionHandle,
  });
}

async function findExistingReview(tripId, reviewerId, transactionHandle) {
  return Review.findOne({
    where: { tripId, reviewerId },
    transaction: transactionHandle,
  });
}

async function createReview({ tripId, bookingId, reviewerId, driverId, rating, comment }, transactionHandle) {
  const created = await Review.create({
    tripId,
    bookingId: bookingId || null,
    reviewerId,
    driverId,
    rating,
    comment: comment ? String(comment).trim() : null,
  }, { transaction: transactionHandle });

  const full = await Review.findByPk(created.id, {
    transaction: transactionHandle,
    include: [
      { model: User, as: 'reviewer', attributes: ['id', 'fullName'] },
    ],
  });
  return serializeReview(full);
}

async function listByDriver(driverId) {
  const reviews = await Review.findAll({
    where: { driverId },
    include: [
      { model: User, as: 'reviewer', attributes: ['id', 'fullName'] },
    ],
    order: [['createdAt', 'DESC']],
  });

  const count = reviews.length;
  const averageRating = count > 0
    ? Number((reviews.reduce((sum, r) => sum + Number(r.rating), 0) / count).toFixed(2))
    : null;

  return {
    driverId,
    averageRating,
    reviewCount: count,
    reviews: reviews.map(serializeReview),
  };
}

async function listByTrip(tripId) {
  const reviews = await Review.findAll({
    where: { tripId },
    include: [
      { model: User, as: 'reviewer', attributes: ['id', 'fullName'] },
    ],
    order: [['createdAt', 'DESC']],
  });
  return reviews.map(serializeReview);
}

async function listMine(firebaseUid) {
  const reviewerId = await findOptionalUserId(firebaseUid);
  if (!reviewerId) return [];
  const reviews = await Review.findAll({
    where: { reviewerId },
    include: [
      { model: User, as: 'reviewer', attributes: ['id', 'fullName'] },
    ],
    order: [['createdAt', 'DESC']],
  });
  return reviews.map(serializeReview);
}

module.exports = {
  transaction,
  resolveUserId,
  findTrip,
  findEligibleBooking,
  findExistingReview,
  createReview,
  listByDriver,
  listByTrip,
  listMine,
};
