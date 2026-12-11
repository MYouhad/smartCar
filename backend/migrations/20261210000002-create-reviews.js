const COLUMNS = [
  'id', 'trip_id', 'reviewer_id', 'reviewee_id', 'rating', 'comment', 'created_at', 'updated_at',
];
const INDEXES = [
  { name: 'reviews_unique_trip_reviewer_reviewee', fields: ['trip_id', 'reviewer_id', 'reviewee_id'], unique: true },
  { name: 'reviews_reviewee_idx', fields: ['reviewee_id'] },
  { name: 'reviews_trip_idx', fields: ['trip_id'] },
];
const FOREIGN_KEYS = [
  { field: 'trip_id', table: 'trips' },
  { field: 'reviewer_id', table: 'users' },
  { field: 'reviewee_id', table: 'users' },
];

module.exports = {
  async up(queryInterface, Sequelize) {
    if (!await queryInterface.tableExists('reviews')) {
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
    }

    const columns = await queryInterface.describeTable('reviews');
    const missing = COLUMNS.filter((column) => !columns[column]);
    if (missing.length) {
      throw new Error(`Existing reviews table is incomplete (${missing.join(', ')}); refusing to baseline it.`);
    }

    let indexes = await queryInterface.showIndex('reviews');
    for (const expected of INDEXES) {
      const sameName = indexes.find((index) => index.name === expected.name);
      if (sameName) {
        const sameColumns = sameName.fields.map((field) => field.attribute || field.name);
        if (JSON.stringify(sameColumns) !== JSON.stringify(expected.fields)
          || Boolean(sameName.unique) !== Boolean(expected.unique)) {
          throw new Error(`Existing index ${expected.name} does not match its migration definition.`);
        }
        continue;
      }
      const equivalent = indexes.some((index) => {
        const fields = index.fields.map((field) => field.attribute || field.name);
        return JSON.stringify(fields) === JSON.stringify(expected.fields)
          && (!expected.unique || index.unique);
      });
      if (!equivalent) {
        await queryInterface.addIndex('reviews', expected.fields, {
          name: expected.name,
          ...(expected.unique ? { unique: true } : {}),
        });
        indexes = await queryInterface.showIndex('reviews');
      }
    }

    const foreignKeys = await queryInterface.getForeignKeyReferencesForTable('reviews');
    for (const expected of FOREIGN_KEYS) {
      const existing = foreignKeys.find((key) => key.columnName === expected.field);
      if (existing) {
        if (existing.referencedTableName !== expected.table || existing.referencedColumnName !== 'id') {
          throw new Error(`Existing reviews foreign key ${expected.field} points to an unexpected target.`);
        }
        continue;
      }
      await queryInterface.addConstraint('reviews', {
        fields: [expected.field],
        type: 'foreign key',
        name: `reviews_${expected.field}_fk`,
        references: { table: expected.table, field: 'id' },
        onUpdate: 'RESTRICT',
        onDelete: 'RESTRICT',
      });
    }
  },

  async down(queryInterface) {
    await queryInterface.dropTable('reviews');
  },
};
