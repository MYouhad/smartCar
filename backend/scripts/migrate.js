'use strict';

const sequelize = require('../src/config/database');
const { runMigrations } = require('../src/config/migration-runner');

runMigrations()
  .then(({ applied }) => {
    console.log(`Dev4 migrations current (${applied.length} tracked).`);
  })
  .catch((error) => {
    console.error(error.message);
    if (error.cause) console.error('Cause:', error.cause.message);
    process.exitCode = 1;
  })
  .finally(() => sequelize.close());
