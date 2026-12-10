const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');
const Trip = require('./trip');
const { User } = require('../services/authentication/authentication.service');

const Review = sequelize.models.Review || sequelize.define('Review', {
  id: { type: DataTypes.UUID, defaultValue: DataTypes.UUIDV4, primaryKey: true },
  tripId: { type: DataTypes.UUID, allowNull: false },
  reviewerId: { type: DataTypes.UUID, allowNull: false },
  revieweeId: { type: DataTypes.UUID, allowNull: false },
  rating: { type: DataTypes.INTEGER, allowNull: false },
  comment: { type: DataTypes.TEXT, allowNull: true },
  createdAt: { type: DataTypes.DATE(3), allowNull: false },
  updatedAt: { type: DataTypes.DATE(3), allowNull: false },
}, {
  tableName: 'reviews',
  underscored: true,
  validate: {
    validRating() {
      if (!Number.isInteger(this.rating) || this.rating < 1 || this.rating > 5) {
        throw new Error('Rating must be an integer from 1 to 5');
      }
    },
  },
});

Review.belongsTo(Trip, { as: 'trip', foreignKey: 'tripId', onDelete: 'RESTRICT', onUpdate: 'RESTRICT' });
Review.belongsTo(User, { as: 'reviewer', foreignKey: 'reviewerId', onDelete: 'RESTRICT', onUpdate: 'RESTRICT' });
Review.belongsTo(User, { as: 'reviewee', foreignKey: 'revieweeId', onDelete: 'RESTRICT', onUpdate: 'RESTRICT' });
Trip.hasMany(Review, { as: 'reviews', foreignKey: 'tripId' });

module.exports = Review;
