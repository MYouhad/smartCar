module.exports = {
  async up(queryInterface, Sequelize) {
    const columns = await queryInterface.describeTable('bookings');
    if (!columns.status) throw new Error('Cannot verify bookings.status before applying rejection migration.');

    if (!columns.rejection_reason) {
      await queryInterface.addColumn('bookings', 'rejection_reason', {
        type: Sequelize.TEXT,
        allowNull: true,
      });
    } else if (!/^TEXT(?:\b|\()/i.test(columns.rejection_reason.type)) {
      throw new Error('Existing bookings.rejection_reason has an unexpected type; refusing to alter it.');
    }

    const statusType = columns.status.type || '';
    const values = [...statusType.matchAll(/'((?:[^']|'')*)'/g)].map((match) => match[1].replace(/''/g, "'"));
    const legacyValues = ['PENDING', 'CONFIRMED', 'CANCELLED', 'COMPLETED'];
    const expectedValues = ['PENDING', 'CONFIRMED', 'CANCELLED', 'REJECTED', 'COMPLETED'];
    if (JSON.stringify(values) === JSON.stringify(expectedValues)) return;
    if (JSON.stringify(values) !== JSON.stringify(legacyValues)) {
      throw new Error('Existing bookings.status enum is unexpected; refusing to replace its values.');
    }
    await queryInterface.changeColumn('bookings', 'status', {
      type: Sequelize.ENUM(...expectedValues),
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
