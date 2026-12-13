const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');
const { User } = require('../services/authentication/authentication.service');
const Vehicle = require('./vehicle');

const Trip = sequelize.define('Trip', {
  id: { type: DataTypes.UUID, defaultValue: DataTypes.UUIDV4, primaryKey: true },
  passengerRequestId: DataTypes.UUID,
  driverId: { type: DataTypes.UUID, allowNull: false },
  vehicleId: { type: DataTypes.UUID, allowNull: false },
  origin: { type: DataTypes.TEXT, allowNull: false },
  destination: { type: DataTypes.TEXT, allowNull: false },
  originLatitude: { type: DataTypes.DOUBLE, allowNull: true },
  originLongitude: { type: DataTypes.DOUBLE, allowNull: true },
  destinationLatitude: { type: DataTypes.DOUBLE, allowNull: true },
  destinationLongitude: { type: DataTypes.DOUBLE, allowNull: true },
  departureAt: { type: DataTypes.DATE(3), allowNull: false },
  seats: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false },
  contributionDh: { type: DataTypes.DECIMAL(10, 2), allowNull: true },
  routeDistanceKm: { type: DataTypes.DECIMAL(10, 2), allowNull: true },
  vehicleCategory: { type: DataTypes.ENUM('CAR', 'MOTORCYCLE'), allowNull: true },
  fuelType: { type: DataTypes.ENUM('DIESEL', 'ESSENCE'), allowNull: true },
  fuelPriceDh: { type: DataTypes.DECIMAL(6, 2), allowNull: true },
  fuelConsumptionLPer100Km: {
    type: DataTypes.DECIMAL(6, 2),
    field: 'fuel_consumption_l_per_100_km',
    allowNull: true,
  },
  estimatedTotalCostDh: { type: DataTypes.DECIMAL(10, 2), allowNull: true },
  confirmedPassengerCount: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false, defaultValue: 0 },
  totalOccupants: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false, defaultValue: 1 },
  pricingFinalizedAt: { type: DataTypes.DATE(3), allowNull: true },
  status: {
    type: DataTypes.ENUM('published', 'in_progress', 'completed', 'cancelled'),
    allowNull: false,
    defaultValue: 'published',
  },
  createdAt: { type: DataTypes.DATE(3), allowNull: false },
  updatedAt: { type: DataTypes.DATE(3), allowNull: false },
}, {
  tableName: 'trips',
  underscored: true,
});

Trip.belongsTo(User, {
  as: 'driver',
  foreignKey: 'driverId',
  onDelete: 'RESTRICT',
  onUpdate: 'RESTRICT',
});

// The migration enforces the composite key (vehicle_id, driver_id).
Trip.belongsTo(Vehicle, { as: 'vehicle', foreignKey: 'vehicleId', constraints: false });
Vehicle.hasMany(Trip, { as: 'trips', foreignKey: 'vehicleId', constraints: false });

module.exports = Trip;
