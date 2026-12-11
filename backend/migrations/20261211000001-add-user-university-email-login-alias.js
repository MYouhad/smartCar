'use strict';

module.exports = {
  async up(queryInterface, Sequelize) {
    const columns = await queryInterface.describeTable('users');
    const addColumn = async (name, definition) => {
      if (!columns[name]) {
        await queryInterface.addColumn('users', name, definition);
        columns[name] = {};
      }
    };

    await addColumn('email_type', {
      type: Sequelize.ENUM('PERSONAL', 'UNIVERSITY'),
      allowNull: false,
      defaultValue: 'PERSONAL',
    });
    await addColumn('personal_email_verified', {
      type: Sequelize.BOOLEAN,
      allowNull: false,
      defaultValue: false,
    });
    await addColumn('university_verification_status', {
      type: Sequelize.ENUM('NOT_SUBMITTED', 'PENDING', 'VERIFIED', 'REJECTED'),
      allowNull: false,
      defaultValue: 'NOT_SUBMITTED',
    });
    await addColumn('profile_completed', {
      type: Sequelize.BOOLEAN,
      allowNull: false,
      defaultValue: false,
    });

    const duplicates = await queryInterface.sequelize.query(
      `SELECT LOWER(TRIM(university_email)) AS university_email, COUNT(*) AS account_count
       FROM users
       WHERE university_email IS NOT NULL AND TRIM(university_email) <> ''
       GROUP BY LOWER(TRIM(university_email))
       HAVING COUNT(*) > 1`,
      { type: Sequelize.QueryTypes.SELECT },
    );

    if (duplicates.length > 0) {
      const aliases = duplicates.map((row) => row.university_email).join(', ');
      throw new Error(`Cannot create unique university email login aliases; duplicates found: ${aliases}`);
    }

    const indexes = await queryInterface.showIndex('users');
    const uniqueUniversityIndex = indexes.find((index) =>
      index.unique && Array.isArray(index.fields) &&
      index.fields.some((field) => field.attribute === 'university_email'),
    );
    if (!uniqueUniversityIndex) {
      await queryInterface.addIndex('users', ['university_email'], {
        name: 'users_university_email_unique',
        unique: true,
      });
    }
  },

  async down(queryInterface) {
    await queryInterface.removeIndex('users', 'users_university_email_unique').catch(() => {});
    await queryInterface.removeColumn('users', 'profile_completed');
    await queryInterface.removeColumn('users', 'university_verification_status');
    await queryInterface.removeColumn('users', 'personal_email_verified');
    await queryInterface.removeColumn('users', 'email_type');
  },
};
