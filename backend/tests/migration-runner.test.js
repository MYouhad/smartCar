'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { migrationFiles, runMigrations } = require('../src/config/migration-runner');

function harness() {
  const history = new Set();
  const calls = [];
  const connection = { id: 'pinned' };
  const sequelize = {
    getDialect: () => 'mysql',
    getQueryInterface: () => ({}),
    connectionManager: {
      getConnection: jest.fn(async () => connection),
      releaseConnection: jest.fn(async () => {}),
    },
    async query(sql, options = {}) {
      calls.push({ sql, connection: options.connection });
      if (sql.includes('GET_LOCK')) return [{ acquired: 1 }];
      if (sql.includes('RELEASE_LOCK')) return [];
      if (sql.includes('SELECT name FROM')) return [...history].map((name) => ({ name }));
      if (sql.includes('INSERT INTO dev4_migration_history')) history.add(options.replacements.name);
      return [];
    },
  };
  return { sequelize, history, calls, connection };
}

function tempMigrations(files) {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'smartcar-migrations-'));
  for (const [name, body] of Object.entries(files)) fs.writeFileSync(path.join(directory, name), body);
  return directory;
}

test('discovers canonical booking and review migrations after Dev4 migrations in stable order', () => {
  const directory = tempMigrations({
    '20261210000002-create-reviews.js': 'module.exports={up:async()=>{}};',
    '20261124000001-legacy.js': 'module.exports={up:async()=>{}};',
    '20261201000001-legacy-vehicle-documents.js': 'module.exports={up:async()=>{}};',
    '20261203000100-create-conversations.js': 'module.exports={up:async()=>{}};',
    '20261210000001-add-booking-rejected-state.js': 'module.exports={up:async()=>{}};',
  });
  try {
    expect(migrationFiles(directory)).toEqual([
      '20261203000100-create-conversations.js',
      '20261210000001-add-booking-rejected-state.js',
      '20261210000002-create-reviews.js',
    ]);
  } finally {
    fs.rmSync(directory, { recursive: true, force: true });
  }
});

afterEach(() => jest.restoreAllMocks());

test('applies pending migrations in filename order and records them once', async () => {
  const directory = tempMigrations({
    '20261204000200-second.js': "module.exports={up:async()=>global.__migrationOrder.push('second')};",
    '20261203000100-first.js': "module.exports={up:async()=>global.__migrationOrder.push('first')};",
  });
  const h = harness();
  global.__migrationOrder = [];
  try {
    await runMigrations({ ...h, directory, logger: {} });
    await runMigrations({ ...h, directory, logger: {} });
    expect(global.__migrationOrder).toEqual(['first', 'second']);
    expect([...h.history]).toEqual(['20261203000100-first.js', '20261204000200-second.js']);
    expect(h.calls.filter((call) => /GET_LOCK|RELEASE_LOCK|migration_history/.test(call.sql))
      .every((call) => call.connection === h.connection)).toBe(true);
    expect(h.sequelize.connectionManager.releaseConnection).toHaveBeenCalledTimes(2);
  } finally {
    delete global.__migrationOrder;
    fs.rmSync(directory, { recursive: true, force: true });
  }
});

test('does not record a failed migration and retries it next run', async () => {
  const directory = tempMigrations({
    '20261203000100-retry.js': "module.exports={up:async()=>{global.__attempts++;if(global.__attempts===1) throw Error('broken')}};",
  });
  const h = harness();
  global.__attempts = 0;
  try {
    await expect(runMigrations({ ...h, directory, logger: {} })).rejects.toThrow(/not recorded as applied/);
    expect(h.history.size).toBe(0);
    await runMigrations({ ...h, directory, logger: {} });
    expect(h.history.size).toBe(1);
    expect(global.__attempts).toBe(2);
    expect(h.calls.filter((call) => call.sql.includes('GET_LOCK') || call.sql.includes('RELEASE_LOCK')))
      .toHaveLength(4);
  } finally {
    delete global.__attempts;
    fs.rmSync(directory, { recursive: true, force: true });
  }
});

test('refuses to run an untracked migration set over an existing Dev4 schema', async () => {
  const h = harness();
  h.sequelize.query = async (sql, options = {}) => {
    if (sql.includes('GET_LOCK')) return [{ acquired: 1 }];
    if (sql.includes('SELECT name FROM')) return [];
    if (sql.includes('SHOW TABLES')) return [{ Tables_in_smartcar: 'messages' }];
    if (sql.includes('RELEASE_LOCK')) return [];
    return [];
  };
  const directory = tempMigrations({ '20261203000100-one.js': 'module.exports={up:async()=>{}};' });
  try {
    await expect(runMigrations({ ...h, directory, logger: {} })).rejects.toThrow(/Untracked Dev4 schema detected/);
    expect(h.history.size).toBe(0);
  } finally {
    fs.rmSync(directory, { recursive: true, force: true });
  }
});

test('fails closed when another runner owns the MySQL advisory lock', async () => {
  const h = harness();
  const directory = tempMigrations({});
  h.sequelize.query = async (sql) => sql.includes('GET_LOCK') ? [{ acquired: 0 }] : [];
  try {
    await expect(runMigrations({ ...h, directory, logger: {} })).rejects.toThrow(/migration lock/);
  } finally {
    fs.rmSync(directory, { recursive: true, force: true });
  }
});
