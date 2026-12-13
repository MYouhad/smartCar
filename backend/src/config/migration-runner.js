'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { QueryTypes } = require('sequelize');
const defaultSequelize = require('./database');

const LOCK_NAME = 'smartcar:dev4:migrations';
// Include the Dev4 messaging/location migrations (03/04), canonical
// booking/review migrations (10), authentication alias migration (11), and
// automatic pricing migration (12).
// The 20261201 vehicle migration is owned by the legacy schema path and may
// already have been applied by model sync.
const DEV4_PREFIX = /^202612(?:03|04|10|11|12|13)\d{6}-.*\.js$/;

function migrationFiles(directory) {
  return fs.readdirSync(directory)
    .filter((name) => DEV4_PREFIX.test(name))
    .sort((a, b) => a.localeCompare(b));
}

async function runMigrations({ sequelize = defaultSequelize, directory = path.resolve(__dirname, '../../migrations'), logger = console } = {}) {
  const originalQueryInterface = sequelize.getQueryInterface();
  const connection = await sequelize.connectionManager.getConnection({ type: 'WRITE', useMaster: true });
  const pinnedSequelize = new Proxy(sequelize, {
    get(target, property) {
      if (property === 'query') return (sql, options = {}) => target.query(sql, { ...options, connection });
      return Reflect.get(target, property);
    },
  });
  const queryInterface = Object.assign(Object.create(originalQueryInterface), { sequelize: pinnedSequelize });
  let locked = false;
  try {
    const lockRows = await pinnedSequelize.query('SELECT GET_LOCK(:name, 30) AS acquired', {
      replacements: { name: LOCK_NAME }, type: QueryTypes.SELECT,
    });
    locked = Number(lockRows[0]?.acquired) === 1;
    if (!locked) throw new Error('Could not acquire the database migration lock within 30 seconds.');

    await pinnedSequelize.query(`CREATE TABLE IF NOT EXISTS dev4_migration_history (
      name VARCHAR(255) NOT NULL PRIMARY KEY,
      applied_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4`);

    const appliedRows = await pinnedSequelize.query('SELECT name FROM dev4_migration_history', { type: QueryTypes.SELECT });
    const applied = new Set(appliedRows.map((row) => row.name));
    const files = migrationFiles(directory);
    if (applied.size === 0) {
      const tables = await pinnedSequelize.query('SHOW TABLES', { type: QueryTypes.SELECT });
      const tableNames = new Set(tables.flatMap((row) => Object.values(row).map(String)));
      const existingDev4Tables = ['conversations', 'messages', 'notifications', 'device_tokens', 'live_trip_locations']
        .filter((name) => tableNames.has(name));
      if (existingDev4Tables.length) {
        throw new Error(`Untracked Dev4 schema detected (${existingDev4Tables.join(', ')}). Refusing migrations; verify and baseline it manually.`);
      }
    }
    for (const name of files) {
      if (applied.has(name)) continue;
      const migration = require(path.join(directory, name));
      if (typeof migration.up !== 'function') throw new Error(`Migration ${name} does not export up(queryInterface).`);
      logger.info?.(`Applying ${name}`);
      try {
        // MySQL commits DDL implicitly. Keep the migration and history insert ordered;
        // transactions still protect migrations on dialects whose DDL is transactional.
        if (sequelize.getDialect() === 'mysql') {
          await migration.up(queryInterface, sequelize.Sequelize || require('sequelize'));
          await pinnedSequelize.query('INSERT INTO dev4_migration_history (name) VALUES (:name)', { replacements: { name } });
        } else {
          await sequelize.transaction(async (transaction) => {
            await migration.up(queryInterface, sequelize.Sequelize || require('sequelize'), { transaction });
            await sequelize.query('INSERT INTO dev4_migration_history (name) VALUES (:name)', { replacements: { name }, transaction });
          });
        }
        applied.add(name);
      } catch (error) {
        throw new Error(`Migration ${name} failed; it was not recorded as applied. Inspect partial MySQL DDL before retrying.`, { cause: error });
      }
    }
    return { applied: files.filter((name) => applied.has(name)), pending: [] };
  } finally {
    try {
      if (locked) await pinnedSequelize.query('SELECT RELEASE_LOCK(:name)', { replacements: { name: LOCK_NAME } });
    } finally {
      await sequelize.connectionManager.releaseConnection(connection);
    }
  }
}

module.exports = { migrationFiles, runMigrations };
