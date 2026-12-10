const { DataTypes } = require('sequelize');

module.exports = {
  async up(queryInterface) {
    await queryInterface.addColumn('messages', 'read_at', {
      type: DataTypes.DATE(3),
      allowNull: true,
    });
  },
  async down(queryInterface) {
    await queryInterface.removeColumn('messages', 'read_at');
  },
};
