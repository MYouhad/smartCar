const { DataTypes } = require('sequelize');
const db = require('../config/database');
const Match = require('./ride-match');
const Vehicle = require('./vehicle');
const { User } = require('../services/authentication/authentication.service');

const Offer = db.define('DriverOffer', {
  id: { type: DataTypes.UUID, primaryKey: true, defaultValue: DataTypes.UUIDV4 },
  requestId: { type: DataTypes.UUID, allowNull: false },
  driverId: { type: DataTypes.UUID, allowNull: false },
  vehicleId: { type: DataTypes.UUID, allowNull: false },
  price: { type: DataTypes.DECIMAL(12, 2), allowNull: false },
  status: { type: DataTypes.ENUM('PENDING', 'ACCEPTED', 'REJECTED'), defaultValue: 'PENDING' },
}, { tableName: 'driver_offers', underscored: true });
Offer.belongsTo(Match, { as: 'request', foreignKey: 'requestId' });
Offer.belongsTo(User, { as: 'driver', foreignKey: 'driverId' });
Offer.belongsTo(Vehicle, { as: 'vehicle', foreignKey: 'vehicleId' });
Match.hasMany(Offer, { as: 'offers', foreignKey: 'requestId' });
module.exports = Offer;
