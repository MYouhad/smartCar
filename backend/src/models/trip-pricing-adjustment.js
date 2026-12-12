const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');

module.exports = sequelize.define('TripPricingAdjustment', {
  id: { type: DataTypes.UUID, defaultValue: DataTypes.UUIDV4, primaryKey: true },
  tripId: { type: DataTypes.UUID, allowNull: false },
  reason: {
    type: DataTypes.ENUM('PUBLISHED', 'TRIP_UPDATED', 'PASSENGER_JOINED', 'PASSENGER_CANCELLED'),
    allowNull: false,
  },
  previousContributionDh: { type: DataTypes.DECIMAL(10, 2), allowNull: true },
  contributionDh: { type: DataTypes.DECIMAL(10, 2), allowNull: false },
  confirmedPassengerCount: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false },
  totalOccupants: { type: DataTypes.INTEGER.UNSIGNED, allowNull: false },
  estimatedTotalCostDh: { type: DataTypes.DECIMAL(10, 2), allowNull: false },
  createdAt: { type: DataTypes.DATE(3), allowNull: false },
}, {
  tableName: 'trip_pricing_adjustments',
  underscored: true,
  timestamps: false,
});
