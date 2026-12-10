module.exports = {
  async up(queryInterface, Sequelize) {
    await queryInterface.createTable('reviews', {
      id: {
        type: Sequelize.UUID,
        defaultValue: Sequelize.UUIDV4,
        primaryKey: true,
        allowNull: false,
      },
      trip_id: {
        type: Sequelize.UUID,
        allowNull: false,
        references: { model: 'trips', key: 'id' },
        onUpdate: 'RESTRICT',
        onDelete: 'RESTRICT',
      },
      reviewer_id: {
        type: Sequelize.UUID,
        allowNull: false,
        references: { model: 'users', key: 'id' },
        onUpdate: 'RESTRICT',
        onDelete: 'RESTRICT',
      },
      reviewee_id: {
        type: Sequelize.UUID,
        allowNull: false,
        references: { model: 'users', key: 'id' },
        onUpdate: 'RESTRICT',
        onDelete: 'RESTRICT',
      },
      rating: {
        type: Sequelize.INTEGER,
        allowNull: false,
      },
      comment: {
        type: Sequelize.TEXT,
        allowNull: true,
      },
      created_at: {
        type: Sequelize.DATE(3),
        allowNull: false,
      },
      updated_at: {
        type: Sequelize.DATE(3),
        allowNull: false,
      },
    });

    await queryInterface.addIndex('reviews', ['trip_id', 'reviewer_id', 'reviewee_id'], {
      name: 'reviews_unique_trip_reviewer_reviewee',
      unique: true,
    });
    await queryInterface.addIndex('reviews', ['reviewee_id'], {
      name: 'reviews_reviewee_idx',
    });
    await queryInterface.addIndex('reviews', ['trip_id'], {
      name: 'reviews_trip_idx',
    });
  },

  async down(queryInterface) {
    await queryInterface.dropTable('reviews');
  },
};
