const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');
const { User } = require('../services/authentication/authentication.service');

const DeviceToken = sequelize.models.DeviceToken || sequelize.define('DeviceToken', {
  id: { type: DataTypes.UUID, defaultValue: DataTypes.UUIDV4, primaryKey: true },
  userId: { type: DataTypes.UUID, allowNull: false },
  token: { type: DataTypes.STRING(512), allowNull: false, unique: true },
  platform: { type: DataTypes.STRING(24), allowNull: true },
}, { tableName: 'device_tokens', underscored: true });

DeviceToken.belongsTo(User, { as: 'user', foreignKey: 'userId', onDelete: 'CASCADE', onUpdate: 'RESTRICT' });
User.hasMany(DeviceToken, { as: 'deviceTokens', foreignKey: 'userId', onDelete: 'CASCADE', onUpdate: 'RESTRICT' });

module.exports = DeviceToken;
