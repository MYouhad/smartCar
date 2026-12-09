const { DataTypes } = require('sequelize');

module.exports = {
  async up(queryInterface) {
    await queryInterface.addColumn('notifications', 'dedupe_key', {
      type: DataTypes.STRING(128),
      allowNull: true,
    });
    await queryInterface.addIndex('notifications', ['user_id', 'dedupe_key'], {
      unique: true,
      name: 'notifications_user_dedupe_unique',
    });
  },

  async down(queryInterface) {
    await queryInterface.removeIndex('notifications', 'notifications_user_dedupe_unique');
    await queryInterface.removeColumn('notifications', 'dedupe_key');
  },
};
