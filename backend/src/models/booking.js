const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');
const { User } = require('../services/authentication/authentication.service');
const Trip = require('./trip');

const Booking = sequelize.models.Booking || sequelize.define('Booking', {
  id: { type: DataTypes.UUID, defaultValue: DataTypes.UUIDV4, primaryKey: true },
  tripId: { type: DataTypes.UUID, allowNull: false },
  passengerId: { type: DataTypes.UUID, allowNull: false },
  seatsBooked: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false },
  rejectionReason: { type: DataTypes.TEXT, allowNull: true },
  status: {
    type: DataTypes.ENUM('PENDING', 'CONFIRMED', 'CANCELLED', 'REJECTED', 'COMPLETED'),
    allowNull: false,
    defaultValue: 'PENDING',
  },
  createdAt: { type: DataTypes.DATE(3), allowNull: false },
  updatedAt: { type: DataTypes.DATE(3), allowNull: false },
}, {
  tableName: 'bookings',
  underscored: true,
});

Booking.belongsTo(Trip, {
  as: 'trip',
  foreignKey: 'tripId',
  onDelete: 'RESTRICT',
  onUpdate: 'RESTRICT',
});
Trip.hasMany(Booking, {
  as: 'bookings',
  foreignKey: 'tripId',
});
Booking.belongsTo(User, {
  as: 'passenger',
  foreignKey: 'passengerId',
  onDelete: 'RESTRICT',
  onUpdate: 'RESTRICT',
});
User.hasMany(Booking, {
  as: 'bookings',
  foreignKey: 'passengerId',
});

module.exports = Booking;
