const { Op } = require('sequelize');
const sequelize = require('../../config/database');
const { User } = require('../../services/authentication/authentication.service');
const Vehicle = require('../../models/vehicle');
const { vehicleDocumentKinds } = require('../../models/vehicle-document-kinds');
const Trip = require('../../models/trip');
const liveTripLocationRepository = require('../../repositories/live-trip-location.repository');
const { notifyTripEndedSafely } = require('../live-trip-location/live-trip-location.cleanup');
const Booking = require('../../models/booking');
const {
  UniversityVerificationRequest,
  VerificationAudit,
} = require('../university-verification/verification.service');

const DEFAULT_PAGE_SIZE = 25;
const MAX_PAGE_SIZE = 100;
const ANALYTICS_PERIODS = Object.freeze({ '7d': 7, '30d': 30, '90d': 90 });

function getPagination({ page, pageSize } = {}) {
  const parsedPage = page === undefined ? 1 : Number(page);
  const parsedPageSize = pageSize === undefined ? DEFAULT_PAGE_SIZE : Number(pageSize);
  if (!Number.isInteger(parsedPage) || parsedPage < 1) {
    const error = new Error('Page must be a positive integer.');
    error.statusCode = 400;
    throw error;
  }
  if (!Number.isInteger(parsedPageSize) || parsedPageSize < 1 || parsedPageSize > MAX_PAGE_SIZE) {
    const error = new Error(`Page size must be an integer between 1 and ${MAX_PAGE_SIZE}.`);
    error.statusCode = 400;
    throw error;
  }
  return {
    page: parsedPage,
    pageSize: parsedPageSize,
    limit: parsedPageSize,
    offset: (parsedPage - 1) * parsedPageSize,
  };
}

function paginationMetadata(page, pageSize, total) {
  return {
    page,
    pageSize,
    total,
    totalPages: Math.ceil(total / pageSize),
  };
}

function dateKey(value) {
  return value instanceof Date
    ? value.toISOString().slice(0, 10)
    : String(value).slice(0, 10);
}

async function getActivityAnalytics({ period = '30d' } = {}) {
  if (!Object.prototype.hasOwnProperty.call(ANALYTICS_PERIODS, period)) {
    const error = new Error('Period must be 7d, 30d, or 90d.');
    error.statusCode = 400;
    throw error;
  }
  const days = ANALYTICS_PERIODS[period];

  const today = new Date();
  const end = new Date(Date.UTC(
    today.getUTCFullYear(),
    today.getUTCMonth(),
    today.getUTCDate() + 1,
  ));
  const start = new Date(end);
  start.setUTCDate(start.getUTCDate() - days);
  const dateExpression = sequelize.fn('DATE', sequelize.col('created_at'));

  async function countByDate(model) {
    const rows = await model.findAll({
      attributes: [
        [dateExpression, 'date'],
        [sequelize.fn('COUNT', sequelize.col('id')), 'count'],
      ],
      where: { createdAt: { [Op.gte]: start, [Op.lt]: end } },
      group: [dateExpression],
      order: [[dateExpression, 'ASC']],
      raw: true,
    });
    return new Map(rows.map((row) => [dateKey(row.date), Number(row.count)]));
  }

  const [users, trips, bookings] = await Promise.all([
    countByDate(User),
    countByDate(Trip),
    countByDate(Booking),
  ]);
  const points = [];
  for (let offset = 0; offset < days; offset += 1) {
    const day = new Date(start);
    day.setUTCDate(day.getUTCDate() + offset);
    const date = day.toISOString().slice(0, 10);
    points.push({
      date,
      users: users.get(date) || 0,
      trips: trips.get(date) || 0,
      bookings: bookings.get(date) || 0,
    });
  }

  return { period, points };
}

async function getOverview() {
  const [
    totalUsers,
    activeUsers,
    pendingUsers,
    suspendedUsers,
    totalVerifications,
    pendingVerifications,
    approvedVerifications,
    declinedVerifications,
    totalVehicles,
    pendingVehicles,
    approvedVehicles,
    rejectedVehicles,
    totalTrips,
    publishedTrips,
    inProgressTrips,
    completedTrips,
    cancelledTrips,
    totalBookings,
    recentAudits,
  ] = await Promise.all([
    User.count(),
    User.count({ where: { status: 'ACTIVE' } }),
    User.count({ where: { status: 'PENDING' } }),
    User.count({ where: { status: 'SUSPENDED' } }),
    UniversityVerificationRequest.count(),
    UniversityVerificationRequest.count({ where: { status: 'pending' } }),
    UniversityVerificationRequest.count({ where: { status: 'approved' } }),
    UniversityVerificationRequest.count({ where: { status: 'declined' } }),
    Vehicle.count(),
    Vehicle.count({ where: { verificationStatus: 'PENDING' } }),
    Vehicle.count({ where: { verificationStatus: 'APPROVED' } }),
    Vehicle.count({ where: { verificationStatus: 'REJECTED' } }),
    Trip.count(),
    Trip.count({ where: { status: 'published' } }),
    Trip.count({ where: { status: 'in_progress' } }),
    Trip.count({ where: { status: 'completed' } }),
    Trip.count({ where: { status: 'cancelled' } }),
    Booking.count(),
    VerificationAudit.findAll({ order: [['created_at', 'DESC']], limit: 15 }),
  ]);

  return {
    users: { total: totalUsers, active: activeUsers, pending: pendingUsers, suspended: suspendedUsers },
    verifications: {
      total: totalVerifications,
      pending: pendingVerifications,
      approved: approvedVerifications,
      declined: declinedVerifications,
    },
    vehicles: { total: totalVehicles, pending: pendingVehicles, approved: approvedVehicles, rejected: rejectedVehicles },
    trips: {
      total: totalTrips,
      published: publishedTrips,
      inProgress: inProgressTrips,
      completed: completedTrips,
      cancelled: cancelledTrips,
    },
    bookings: { total: totalBookings },
    recentActivity: recentAudits.map((a) => ({
      id: a.id,
      firebaseUid: a.firebaseUid,
      action: a.action,
      actorUid: a.actorUid,
      reason: a.reason,
      createdAt: a.createdAt,
    })),
  };
}

async function listUsers({ status, verificationStatus, accountType, search, page, pageSize } = {}) {
  const pagination = getPagination({ page, pageSize });
  const where = {};
  if (status && status !== 'ALL') where.status = status.toUpperCase();
  if (verificationStatus && verificationStatus !== 'ALL') {
    where.verificationStatus = verificationStatus.toUpperCase();
  }
  if (accountType && accountType !== 'ALL') {
    where.accountType = accountType.toUpperCase();
  }
  if (search && String(search).trim()) {
    const q = `%${String(search).trim()}%`;
    where[Op.or] = [
      { fullName: { [Op.like]: q } },
      { email: { [Op.like]: q } },
      { universityEmail: { [Op.like]: q } },
      { university: { [Op.like]: q } },
    ];
  }

  const result = await User.findAndCountAll({
    where,
    order: [['created_at', 'DESC']],
    limit: pagination.limit,
    offset: pagination.offset,
  });
  return {
    items: result.rows.map((u) => ({
      id: u.id,
      firebaseUid: u.firebaseUid,
      fullName: u.fullName,
      email: u.email,
      universityEmail: u.universityEmail,
      accountType: u.accountType,
      university: u.university,
      faculty: u.faculty,
      role: u.role,
      activeMode: u.activeMode,
      verificationStatus: u.verificationStatus,
      universityVerified: u.universityVerified,
      status: u.status,
      createdAt: u.createdAt,
    })),
    pagination: paginationMetadata(pagination.page, pagination.pageSize, result.count),
  };
}

async function updateUserStatus(firebaseUid, actorUid, nextStatus, reason) {
  const normalized = String(nextStatus || '').trim().toUpperCase();
  if (!['SUSPENDED', 'ACTIVE'].includes(normalized)) {
    const error = new Error('Status must be SUSPENDED or ACTIVE.');
    error.statusCode = 400;
    throw error;
  }
  if (normalized === 'SUSPENDED' && !String(reason || '').trim()) {
    const error = new Error('A suspension reason is required.');
    error.statusCode = 400;
    throw error;
  }

  const user = await User.findOne({ where: { firebaseUid } });
  if (!user) {
    const error = new Error('User not found.');
    error.statusCode = 404;
    throw error;
  }

  const finalStatus = normalized === 'SUSPENDED'
    ? 'SUSPENDED'
    : (user.universityVerified ? 'ACTIVE' : 'PENDING');

  await sequelize.transaction(async (transaction) => {
    await user.update({ status: finalStatus }, { transaction });
    await VerificationAudit.create({
      firebaseUid,
      action: normalized === 'SUSPENDED' ? 'REJECTED' : 'APPROVED',
      actorUid,
      reason: normalized === 'SUSPENDED'
        ? `Account suspended: ${String(reason).trim()}`
        : 'Account reactivated by Admin',
    }, { transaction });
  });

  return {
    firebaseUid: user.firebaseUid,
    status: finalStatus,
    verificationStatus: user.verificationStatus,
  };
}

async function listVehicles({ status, search, page, pageSize } = {}) {
  const pagination = getPagination({ page, pageSize });
  const where = {};
  if (status && status !== 'ALL') where.verificationStatus = status.toUpperCase();
  const searchTerm = search && String(search).trim()
    ? `%${String(search).trim()}%`
    : null;
  if (searchTerm) {
    where[Op.or] = [
      { make: { [Op.like]: searchTerm } },
      { model: { [Op.like]: searchTerm } },
      { registrationNumber: { [Op.like]: searchTerm } },
      { '$owner.fullName$': { [Op.like]: searchTerm } },
      { '$owner.email$': { [Op.like]: searchTerm } },
    ];
  }

  const result = await Vehicle.findAndCountAll({
    where,
    include: [{ model: User, as: 'owner', attributes: ['id', 'firebaseUid', 'fullName', 'email'] }],
    order: [['createdAt', 'DESC']],
    limit: pagination.limit,
    offset: pagination.offset,
    distinct: true,
    subQuery: false,
  });

  const rows = result.rows.map((v) => {
    const keys = typeof v.documentKeys === 'string' ? JSON.parse(v.documentKeys) : v.documentKeys;
    const documentKinds = vehicleDocumentKinds.filter((kind) =>
      Boolean(keys?.[kind] || (kind === 'registrationFront' && v.registrationPhotoKey)));
    return {
      id: v.id,
      make: v.make,
      model: v.model,
      color: v.color,
      year: v.year,
      registrationNumber: v.registrationNumber,
      documentKinds,
      passengerCapacity: v.passengerCapacity,
      verificationStatus: v.verificationStatus,
      rejectionReason: v.rejectionReason,
      reviewedAt: v.reviewedAt,
      createdAt: v.createdAt,
      owner: v.owner
        ? { id: v.owner.id, firebaseUid: v.owner.firebaseUid, fullName: v.owner.fullName, email: v.owner.email }
        : null,
    };
  });

  return {
    items: rows,
    pagination: paginationMetadata(pagination.page, pagination.pageSize, result.count),
  };
}

async function decideVehicle(vehicleId, actorUid, decision, reason) {
  const normalized = String(decision || '').trim().toUpperCase();
  if (!['APPROVED', 'REJECTED'].includes(normalized)) {
    const error = new Error('Decision must be APPROVED or REJECTED.');
    error.statusCode = 400;
    throw error;
  }
  if (normalized === 'REJECTED' && !String(reason || '').trim()) {
    const error = new Error('A rejection reason is required.');
    error.statusCode = 400;
    throw error;
  }

  const adminUser = await User.findOne({ where: { firebaseUid: actorUid } });
  const vehicleResult = await sequelize.transaction(async (transaction) => {
    const vehicle = await Vehicle.findByPk(vehicleId, {
      include: [{ model: User, as: 'owner', attributes: ['firebaseUid'] }],
      transaction,
      lock: transaction.LOCK.UPDATE,
    });
    if (!vehicle) {
      const error = new Error('Vehicle not found.');
      error.statusCode = 404;
      throw error;
    }
    const now = new Date();
    await vehicle.update({
      verificationStatus: normalized,
      reviewedAt: now,
      reviewedBy: adminUser?.id || null,
      rejectionReason: normalized === 'REJECTED' ? String(reason).trim() : null,
    }, { transaction });

    let cancelledTripIds = [];
    if (normalized === 'REJECTED') {
      const cancelledTrips = await Trip.findAll({
        attributes: ['id'], where: { vehicleId: vehicle.id, status: 'published' },
        transaction, lock: transaction.LOCK.UPDATE,
      });
      cancelledTripIds = cancelledTrips.map((trip) => trip.id);
      await Trip.update({ status: 'cancelled' }, {
        where: { vehicleId: vehicle.id, status: 'published' },
        transaction,
      });
    }

    if (vehicle.owner?.firebaseUid) {
      await VerificationAudit.create({
        firebaseUid: vehicle.owner.firebaseUid,
        action: normalized,
        actorUid,
        reason: `Vehicle ${vehicle.registrationNumber}: ${normalized === 'REJECTED' ? String(reason).trim() : 'Approved'}`,
      }, { transaction });
    }
    return { vehicle, cancelledTripIds };
  });

  for (const tripId of vehicleResult.cancelledTripIds) {
    try {
      await liveTripLocationRepository.terminate(tripId);
      await notifyTripEndedSafely(tripId);
    } catch (error) {
      console.error(`Post-commit live-location cleanup failed for trip ${tripId}:`, error);
    }
  }
  const vehicle = vehicleResult.vehicle;

  return {
    id: vehicle.id,
    verificationStatus: vehicle.verificationStatus,
    rejectionReason: vehicle.rejectionReason,
    reviewedAt: vehicle.reviewedAt,
  };
}

async function listTrips({ status, search, page, pageSize } = {}) {
  const pagination = getPagination({ page, pageSize });
  const where = {};
  if (status && status !== 'ALL') where.status = status.toLowerCase();
  const searchTerm = search && String(search).trim()
    ? `%${String(search).trim()}%`
    : null;
  if (searchTerm) {
    where[Op.or] = [
      { origin: { [Op.like]: searchTerm } },
      { destination: { [Op.like]: searchTerm } },
      { '$driver.fullName$': { [Op.like]: searchTerm } },
      { '$driver.email$': { [Op.like]: searchTerm } },
      { '$vehicle.registrationNumber$': { [Op.like]: searchTerm } },
    ];
  }
  const result = await Trip.findAndCountAll({
    where,
    include: [
      { model: User, as: 'driver', attributes: ['id', 'firebaseUid', 'fullName', 'email'] },
      { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'registrationNumber'] },
    ],
    order: [['departureAt', 'DESC']],
    limit: pagination.limit,
    offset: pagination.offset,
    distinct: true,
    subQuery: false,
  });

  const rows = result.rows.map((t) => ({
    id: t.id,
    origin: t.origin,
    destination: t.destination,
    departureAt: t.departureAt,
    seats: t.seats,
    contributionDh: t.contributionDh,
    status: t.status,
    createdAt: t.createdAt,
    driver: t.driver ? { fullName: t.driver.fullName, email: t.driver.email, firebaseUid: t.driver.firebaseUid } : null,
    vehicle: t.vehicle ? { make: t.vehicle.make, model: t.vehicle.model, registrationNumber: t.vehicle.registrationNumber } : null,
  }));

  return {
    items: rows,
    pagination: paginationMetadata(pagination.page, pagination.pageSize, result.count),
  };
}

async function cancelTrip(tripId, actorUid, reason) {
  if (!String(reason || '').trim()) {
    const error = new Error('A cancellation reason is required.');
    error.statusCode = 400;
    throw error;
  }
  const trip = await Trip.findByPk(tripId, {
    include: [{ model: User, as: 'driver', attributes: ['firebaseUid'] }],
  });
  if (!trip) {
    const error = new Error('Trip not found.');
    error.statusCode = 404;
    throw error;
  }

  await sequelize.transaction(async (transaction) => {
    await trip.update({ status: 'cancelled' }, { transaction });
    await liveTripLocationRepository.terminate(tripId, transaction);
    if (trip.driver?.firebaseUid) {
      await VerificationAudit.create({
        firebaseUid: trip.driver.firebaseUid,
        action: 'REJECTED',
        actorUid,
        reason: `Trip ${trip.id} cancelled by Admin: ${String(reason).trim()}`,
      }, { transaction });
    }
  });

  try {
    await notifyTripEndedSafely(tripId);
  } catch (error) {
    console.error(`Post-commit live-location cleanup failed for trip ${tripId}:`, error);
  }

  return { id: trip.id, status: 'cancelled' };
}

async function listActivityLogs({ limit = 100 } = {}) {
  const logs = await VerificationAudit.findAll({
    order: [['created_at', 'DESC']],
    limit: Math.min(Number(limit) || 100, 300),
  });

  const uids = Array.from(
    new Set(
      logs
        .flatMap((l) => [l.firebaseUid, l.actorUid])
        .filter(Boolean),
    ),
  );

  const users = uids.length
    ? await User.findAll({
        where: { firebaseUid: { [Op.in]: uids } },
        attributes: [
          'id',
          'firebaseUid',
          'fullName',
          'email',
          'universityEmail',
          'accountType',
          'university',
          'faculty',
          'role',
          'systemRole',
          'status',
          'verificationStatus',
        ],
      })
    : [];

  const userMap = new Map(users.map((u) => [u.firebaseUid, u]));

  return logs.map((l) => {
    const target = userMap.get(l.firebaseUid);
    const actor = l.actorUid ? userMap.get(l.actorUid) : null;
    return {
      id: l.id,
      firebaseUid: l.firebaseUid,
      action: l.action,
      actorUid: l.actorUid,
      reason: l.reason,
      createdAt: l.createdAt,
      targetUser: target
        ? {
            id: target.id,
            fullName: target.fullName,
            email: target.email,
            universityEmail: target.universityEmail,
            accountType: target.accountType,
            university: target.university,
            faculty: target.faculty,
            role: target.role,
            systemRole: target.systemRole,
            status: target.status,
            verificationStatus: target.verificationStatus,
          }
        : null,
      actorUser: actor
        ? {
            fullName: actor.fullName,
            email: actor.email,
            systemRole: actor.systemRole,
          }
        : null,
    };
  });
}

module.exports = {
  getOverview,
  getActivityAnalytics,
  listUsers,
  updateUserStatus,
  listVehicles,
  decideVehicle,
  listTrips,
  cancelTrip,
  listActivityLogs,
};
