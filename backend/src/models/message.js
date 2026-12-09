const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');
const Conversation = require('./conversation');
const { User } = require('../services/authentication/authentication.service');

const Message = sequelize.models.Message || sequelize.define('Message', {
  id: { type: DataTypes.UUID, defaultValue: DataTypes.UUIDV4, primaryKey: true },
  conversationId: { type: DataTypes.UUID, allowNull: false },
  senderId: { type: DataTypes.UUID, allowNull: false },
  text: { type: DataTypes.TEXT, allowNull: false },
  readAt: { type: DataTypes.DATE(3), allowNull: true },
}, { tableName: 'messages', underscored: true });

Message.belongsTo(Conversation, { as: 'conversation', foreignKey: 'conversationId', onDelete: 'RESTRICT', onUpdate: 'RESTRICT' });
Conversation.hasMany(Message, { as: 'messages', foreignKey: 'conversationId', onDelete: 'RESTRICT', onUpdate: 'RESTRICT' });
Message.belongsTo(User, { as: 'sender', foreignKey: 'senderId', onDelete: 'RESTRICT', onUpdate: 'RESTRICT' });

module.exports = Message;
