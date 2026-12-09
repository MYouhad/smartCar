const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');
const Booking = require('./booking');

const Conversation = sequelize.models.Conversation || sequelize.define('Conversation', {
  id: { type: DataTypes.UUID, defaultValue: DataTypes.UUIDV4, primaryKey: true },
  bookingId: { type: DataTypes.UUID, allowNull: false, unique: true },
}, { tableName: 'conversations', underscored: true });

Conversation.belongsTo(Booking, { as: 'booking', foreignKey: 'bookingId', onDelete: 'RESTRICT', onUpdate: 'RESTRICT' });
Booking.hasOne(Conversation, { as: 'conversation', foreignKey: 'bookingId', onDelete: 'RESTRICT', onUpdate: 'RESTRICT' });

module.exports = Conversation;
