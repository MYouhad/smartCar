const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');
const { User } = require('../services/authentication/authentication.service');
const Trip = require('./trip');
const Booking = require('./booking');

const Review = sequelize.models.Review || sequelize.define('Review', {
  id: { type: DataTypes.UUID, defaultValue: DataTypes.UUIDV4, primaryKey: true },
  tripId: { type: DataTypes.UUID, allowNull: false },
  bookingId: { type: DataTypes.UUID, allowNull: true },
  reviewerId: { type: DataTypes.UUID, allowNull: false },
  driverId: { type: DataTypes.UUID, allowNull: false },
  rating: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false },
  comment: { type: DataTypes.TEXT, allowNull: true },
  createdAt: { type: DataTypes.DATE(3), allowNull: false },
  updatedAt: { type: DataTypes.DATE(3), allowNull: false },
}, {
  tableName: 'reviews',
  underscored: true,
  indexes: [
    {
      unique: true,
      fields: ['trip_id', 'reviewer_id'],
      name: 'reviews_trip_reviewer_unique',
    },
  ],
});

Review.belongsTo(Trip, {
  as: 'trip',
  foreignKey: 'tripId',
  onDelete: 'RESTRICT',
  onUpdate: 'RESTRICT',
});
Trip.hasMany(Review, {
  as: 'reviews',
  foreignKey: 'tripId',
});

Review.belongsTo(Booking, {
  as: 'booking',
  foreignKey: 'bookingId',
  onDelete: 'SET NULL',
  onUpdate: 'CASCADE',
});

Review.belongsTo(User, {
  as: 'reviewer',
  foreignKey: 'reviewerId',
  onDelete: 'RESTRICT',
  onUpdate: 'RESTRICT',
});

Review.belongsTo(User, {
  as: 'driver',
  foreignKey: 'driverId',
  onDelete: 'RESTRICT',
  onUpdate: 'RESTRICT',
});

module.exports = Review;
