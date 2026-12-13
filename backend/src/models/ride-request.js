const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');
const { User } = require('../services/authentication/authentication.service');

const RideRequest = sequelize.define('RideRequest', {
  id: { type: DataTypes.UUID, defaultValue: DataTypes.UUIDV4, primaryKey: true },
  passengerId: { type: DataTypes.UUID, allowNull: false },
  origin: { type: DataTypes.STRING, allowNull: false },
  destination: { type: DataTypes.STRING, allowNull: false },
  departureAt: { type: DataTypes.DATE(3), allowNull: false },
  seats: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false },
  contributionDh: { type: DataTypes.DECIMAL(8, 2), allowNull: false },
  creatorRole: { type: DataTypes.STRING(16), allowNull: false, defaultValue: 'PASSENGER' },
  status: { type: DataTypes.STRING(16), allowNull: false, defaultValue: 'PENDING' },
  originLatitude: DataTypes.DOUBLE,
  originLongitude: DataTypes.DOUBLE,
  destinationLatitude: DataTypes.DOUBLE,
  destinationLongitude: DataTypes.DOUBLE,
  notes: DataTypes.TEXT,
  originAddress: DataTypes.STRING(500),
  destinationAddress: DataTypes.STRING(500),
  routeDistanceKm: DataTypes.DOUBLE,
  routeDurationMinutes: DataTypes.INTEGER.UNSIGNED,
  routeGeometry: DataTypes.JSON,
  createdAt: { type: DataTypes.DATE(3), allowNull: false, defaultValue: DataTypes.NOW },
  acceptedAt: DataTypes.DATE(3),
  acceptedTripId: { type: DataTypes.UUID, allowNull: true },
}, { tableName: 'ride_requests', underscored: true, timestamps: false });
RideRequest.belongsTo(User, { as: 'passenger', foreignKey: 'passengerId' });

module.exports = RideRequest;
