const mysql = require('mysql2/promise');
const { DataTypes } = require('sequelize');
const sequelize = require('./database');
const environment = require('./environment');
const { User } = require('../services/authentication/authentication.service');
const Vehicle = require('../models/vehicle');
const Trip = require('../models/trip');
const Booking = require('../models/booking');
const verificationService = require('../modules/university-verification/verification.service');
const { runMigrations } = require('./migration-runner');

async function syncLegacyBookingTable(bookingModel = Booking, database = sequelize) {
  const attributes = { ...bookingModel.getAttributes() };
  delete attributes.rejectionReason;
  attributes.status = {
    ...attributes.status,
    type: DataTypes.ENUM('PENDING', 'CONFIRMED', 'CANCELLED', 'COMPLETED'),
  };

  const LegacyBooking = database.models.LegacyBookingSchema || database.define(
    'LegacyBookingSchema',
    attributes,
    { tableName: 'bookings', underscored: true, timestamps: false },
  );
  await LegacyBooking.sync();
}

async function ensureDatabaseExists() {
  const rawUrl = environment.databaseUrl || 'mysql://root:@127.0.0.1:3306/smartcar';
  const parsed = new URL(rawUrl);
  const dbName = parsed.pathname.replace(/^\//, '') || 'smartcar';
  const connection = await mysql.createConnection({
    host: parsed.hostname,
    port: Number(parsed.port || 3306),
    user: decodeURIComponent(parsed.username || 'root'),
    password: decodeURIComponent(parsed.password || ''),
  });
  try {
    await connection.query(`CREATE DATABASE IF NOT EXISTS \`${dbName}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;`);
  } finally {
    await connection.end();
  }
}

async function initDatabase() {
  await ensureDatabaseExists();
  await sequelize.authenticate();

  await User.sync({ alter: true });
  await Vehicle.sync({ alter: true });
  await Trip.sync({ alter: true });
  // Keep the original table initialization behavior, but create only its
  // legacy columns. Versioned migrations own the rejection field and enum.
  await syncLegacyBookingTable();
  await verificationService.University.sync();
  await verificationService.UniversityVerificationRequest.sync({ alter: true });
  await verificationService.UniversityEmailChallenge.sync({ alter: true });
  await verificationService.VerificationAudit.sync();
  await runMigrations();
  await verificationService.listUniversities();

  console.log('MySQL database and all SmartCar tables initialized.');
}

module.exports = initDatabase;
module.exports.syncLegacyBookingTable = syncLegacyBookingTable;
