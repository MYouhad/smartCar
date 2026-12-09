const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');
const { User } = require('../services/authentication/authentication.service');

const Notification = sequelize.models.Notification || sequelize.define('Notification', {
  id: { type: DataTypes.UUID, defaultValue: DataTypes.UUIDV4, primaryKey: true },
  userId: { type: DataTypes.UUID, allowNull: false },
  title: { type: DataTypes.STRING(255), allowNull: false },
  body: { type: DataTypes.TEXT, allowNull: false },
  data: { type: DataTypes.JSON, allowNull: false, defaultValue: {} },
  dedupeKey: { type: DataTypes.STRING(128), allowNull: true },
  readAt: { type: DataTypes.DATE(3), allowNull: true },
}, {
  tableName: 'notifications',
  underscored: true,
  indexes: [{ unique: true, fields: ['userId', 'dedupeKey'], name: 'notifications_user_dedupe_unique' }],
});

Notification.belongsTo(User, { as: 'user', foreignKey: 'userId', onDelete: 'RESTRICT', onUpdate: 'RESTRICT' });
User.hasMany(Notification, { as: 'notifications', foreignKey: 'userId', onDelete: 'RESTRICT', onUpdate: 'RESTRICT' });

module.exports = Notification;
