const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');
const Trip = require('./trip');

const LiveTripLocation = sequelize.models.LiveTripLocation || sequelize.define('LiveTripLocation', {
  tripId: { type: DataTypes.UUID, primaryKey: true },
  latitude: { type: DataTypes.DOUBLE, allowNull: false },
  longitude: { type: DataTypes.DOUBLE, allowNull: false },
  updatedAt: { type: DataTypes.DATE(3), allowNull: false },
}, { tableName: 'live_trip_locations', underscored: true, createdAt: false });

LiveTripLocation.belongsTo(Trip, { as: 'trip', foreignKey: 'tripId', onDelete: 'CASCADE', onUpdate: 'RESTRICT' });

module.exports = LiveTripLocation;
