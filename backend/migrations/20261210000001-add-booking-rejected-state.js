module.exports = {
  async up(queryInterface, Sequelize) {
    await queryInterface.addColumn('bookings', 'rejection_reason', {
      type: Sequelize.TEXT,
      allowNull: true,
    });

    await queryInterface.changeColumn('bookings', 'status', {
      type: Sequelize.ENUM('PENDING', 'CONFIRMED', 'CANCELLED', 'REJECTED', 'COMPLETED'),
      allowNull: false,
      defaultValue: 'PENDING',
    });
  },

  async down(queryInterface) {
    await queryInterface.changeColumn('bookings', 'status', {
      type: require('sequelize').ENUM('PENDING', 'CONFIRMED', 'CANCELLED', 'COMPLETED'),
      allowNull: false,
      defaultValue: 'PENDING',
    });
    await queryInterface.removeColumn('bookings', 'rejection_reason');
  },
};
