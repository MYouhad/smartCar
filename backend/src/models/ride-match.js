const { DataTypes } = require('sequelize');
const db = require('../config/database');

module.exports = db.define('RideMatch', {
  id: { type: DataTypes.UUID, primaryKey: true },
  passengerId: { type: DataTypes.UUID, allowNull: false },
  itinerary: {
    type: DataTypes.JSON,
    allowNull: false,
    get() {
      const value = this.getDataValue('itinerary');
      // MariaDB exposes JSON as LONGTEXT, unlike MySQL's native JSON type.
      return typeof value === 'string' ? JSON.parse(value) : value;
    },
  },
  status: { type: DataTypes.STRING(24), allowNull: false },
  requestedDeparture: DataTypes.DATE(3),
  bookingId: DataTypes.UUID,
}, { tableName: 'ride_matches', underscored: true });
