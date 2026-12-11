const fs = require('fs');
const path = require('path');
const { DataTypes, Op } = require('sequelize');
const sequelize = require('../../config/database');
const {
  normalizeEmail,
  validateUniversityEmail,
  getAccountTypeFromEmail,
} = require('./university-email');

const User = sequelize.models.User || sequelize.define('User', {
  id: {
    type: DataTypes.UUID,
    defaultValue: DataTypes.UUIDV4,
    primaryKey: true,
  },
  firebaseUid: { type: DataTypes.STRING, allowNull: false, unique: true },
  fullName: { type: DataTypes.STRING, allowNull: false },
  email: { type: DataTypes.STRING, allowNull: false, unique: true },
  universityEmail: { type: DataTypes.STRING, allowNull: true, unique: true },
  universityEmailVerified: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: false },
  universityEmailVerifiedAt: { type: DataTypes.DATE, allowNull: true },
  emailType: { type: DataTypes.ENUM('PERSONAL', 'UNIVERSITY'), allowNull: false, defaultValue: 'PERSONAL' },
  personalEmailVerified: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: false },
  universityVerificationStatus: { type: DataTypes.ENUM('NOT_SUBMITTED', 'PENDING', 'VERIFIED', 'REJECTED'), allowNull: false, defaultValue: 'NOT_SUBMITTED' },
  profileCompleted: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: false },
  accountType: {
    type: DataTypes.ENUM('STUDENT', 'STAFF'),
    allowNull: false,
  },
  university: { type: DataTypes.STRING, allowNull: false },
  emailVerified: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: false },
  universityVerified: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: false },
  systemRole: {
    type: DataTypes.ENUM('USER', 'ADMIN'),
    allowNull: false,
    defaultValue: 'USER',
  },
  studentCardUrl: { type: DataTypes.STRING, allowNull: true },
  verificationStatus: {
    type: DataTypes.ENUM(
      'NOT_SUBMITTED',
      'PENDING',
      'APPROVED',
      'REJECTED',
      'REQUIRES_RESUBMISSION',
    ),
    allowNull: false,
    defaultValue: 'NOT_SUBMITTED',
  },
  studentId: { type: DataTypes.STRING, allowNull: true },
  faculty: { type: DataTypes.STRING, allowNull: true },
  department: { type: DataTypes.STRING, allowNull: true },
  submittedAt: { type: DataTypes.DATE, allowNull: true },
  reviewedAt: { type: DataTypes.DATE, allowNull: true },
  rejectionReason: { type: DataTypes.TEXT, allowNull: true },
  role: {
    type: DataTypes.ENUM('PASSENGER', 'DRIVER'),
    allowNull: false,
    defaultValue: 'PASSENGER',
  },
  activeMode: {
    type: DataTypes.ENUM('PASSENGER', 'DRIVER'),
    allowNull: false,
    defaultValue: 'PASSENGER',
  },
  driverProfile: {
    type: DataTypes.JSON,
    allowNull: true,
  },
  status: {
    type: DataTypes.ENUM('PENDING', 'ACTIVE', 'SUSPENDED'),
    allowNull: false,
    defaultValue: 'PENDING',
  },
}, {
  tableName: 'users',
  underscored: true,
});

async function ensureSchema() {
  await sequelize.authenticate();
  await ensureUserColumns();
  await User.sync();
}

async function ensureUserColumns() {
  const queryInterface = sequelize.getQueryInterface();
  let columns;
  try {
    columns = await queryInterface.describeTable('users');
  } catch (error) {
    if (error?.original?.errno === 1146) return;
    throw error;
  }

  const addColumn = async (name, definition) => {
    if (!columns[name]) {
      await queryInterface.addColumn('users', name, definition);
      columns[name] = {};
    }
  };

  await addColumn('student_card_url', {
    type: DataTypes.STRING(500),
    allowNull: true,
  });
  await addColumn('verification_status', {
    type: DataTypes.ENUM(
      'NOT_SUBMITTED',
      'PENDING',
      'APPROVED',
      'REJECTED',
      'REQUIRES_RESUBMISSION',
    ),
    allowNull: false,
    defaultValue: 'NOT_SUBMITTED',
  });
  await addColumn('student_id', { type: DataTypes.STRING, allowNull: true });
  await addColumn('faculty', { type: DataTypes.STRING, allowNull: true });
  await addColumn('department', { type: DataTypes.STRING, allowNull: true });
  await addColumn('submitted_at', { type: DataTypes.DATE, allowNull: true });
  await addColumn('reviewed_at', { type: DataTypes.DATE, allowNull: true });
  await addColumn('rejection_reason', { type: DataTypes.TEXT, allowNull: true });
  await addColumn('email_type', {
    type: DataTypes.ENUM('PERSONAL', 'UNIVERSITY'),
    allowNull: false,
    defaultValue: 'PERSONAL',
  });
  await addColumn('personal_email_verified', {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: false,
  });
  await addColumn('university_verification_status', {
    type: DataTypes.ENUM('NOT_SUBMITTED', 'PENDING', 'VERIFIED', 'REJECTED'),
    allowNull: false,
    defaultValue: 'NOT_SUBMITTED',
  });
  await addColumn('profile_completed', {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: false,
  });
  await addColumn('role', {
    type: DataTypes.ENUM('PASSENGER', 'DRIVER'),
    allowNull: false,
    defaultValue: 'PASSENGER',
  });
  await addColumn('active_mode', {
    type: DataTypes.ENUM('PASSENGER', 'DRIVER'),
    allowNull: false,
    defaultValue: 'PASSENGER',
  });
  await addColumn('driver_profile', {
    type: DataTypes.JSON,
    allowNull: true,
  });
}

function saveStudentCard(firebaseUid, body) {
  if (!body?.studentCard) return null;
  const allowedMimeTypes = new Set([
    'image/jpeg',
    'image/png',
    'image/webp',
  ]);
  const mimeType = String(body.studentCardMimeType || '').toLowerCase();
  if (!allowedMimeTypes.has(mimeType)) {
    const error = new Error('Student card must be a JPG, PNG or WEBP image.');
    error.statusCode = 400;
    throw error;
  }

  let bytes;
  try {
    bytes = Buffer.from(body.studentCard, 'base64');
  } catch (_error) {
    const error = new Error('Invalid student card upload.');
    error.statusCode = 400;
    throw error;
  }
  if (!bytes.length || bytes.length > 5 * 1024 * 1024) {
    const error = new Error('Student card image must be smaller than 5 MB.');
    error.statusCode = 400;
    throw error;
  }
  const isJpeg = bytes.length >= 3 &&
    bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
  const isPng = bytes.length >= 8 &&
    bytes[0] === 0x89 &&
    bytes.subarray(1, 4).toString() === 'PNG';
  const isWebp = bytes.length >= 12 &&
    bytes.subarray(0, 4).toString('ascii') === 'RIFF' &&
    bytes.subarray(8, 12).toString('ascii') === 'WEBP';
  if (!isJpeg && !isPng && !isWebp) {
    const error = new Error(
      'The uploaded student card is not a valid JPG, PNG or WEBP image.',
    );
    error.statusCode = 400;
    throw error;
  }

  const extension = {
    'image/jpeg': '.jpg',
    'image/png': '.png',
    'image/webp': '.webp',
  }[mimeType];
  const uploadDirectory = path.join(process.cwd(), 'uploads', 'student-cards');
  fs.mkdirSync(uploadDirectory, { recursive: true });
  const fileName = `${firebaseUid}-${Date.now()}${extension}`;
  fs.writeFileSync(path.join(uploadDirectory, fileName), bytes);
  return `/uploads/student-cards/${fileName}`;
}

async function syncProfile(decodedToken, body = {}, options = {}) {
  await ensureSchema();

  const email = normalizeEmail(decodedToken.email);
  if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    const error = new Error('Invalid email address.');
    error.statusCode = 400;
    throw error;
  }

  const requestedType =
    typeof body.accountType === 'string' && ['STUDENT', 'STAFF'].includes(body.accountType.trim().toUpperCase())
      ? body.accountType.trim().toUpperCase()
      : (getAccountTypeFromEmail(email) || 'STUDENT');

  if (options.requireVerifiedEmail && decodedToken.email_verified !== true) {
    const error = new Error('Email verification is required.');
    error.statusCode = 403;
    throw error;
  }

  const studentCardUrl = saveStudentCard(decodedToken.uid, body);
  const existingUser = await User.findOne({
    where: { firebaseUid: decodedToken.uid },
  });

  const [user, created] = await User.findOrCreate({
    where: { firebaseUid: decodedToken.uid },
    defaults: {
      firebaseUid: decodedToken.uid,
      fullName: body.fullName?.trim() || decodedToken.name || email.split('@')[0],
      email,
      accountType: requestedType,
      university: body.university?.trim() || '',
      emailVerified: decodedToken.email_verified === true,
      universityVerified: false,
      emailType: String(body.emailType || 'PERSONAL').trim().toUpperCase() === 'UNIVERSITY' ? 'UNIVERSITY' : 'PERSONAL',
      personalEmailVerified: decodedToken.email_verified === true,
      universityEmailVerified: false,
      universityVerificationStatus: 'NOT_SUBMITTED',
      profileCompleted: false,
      studentCardUrl,
      verificationStatus: studentCardUrl ? 'PENDING' : 'NOT_SUBMITTED',
      role: 'PASSENGER',
      activeMode: 'PASSENGER',
      driverProfile: null,
    },
  });

  if (!created) {
    const updates = {
      fullName: body.fullName?.trim() || user.fullName,
      email,
      emailVerified: decodedToken.email_verified === true,
      personalEmailVerified: decodedToken.email_verified === true,
      verificationStatus: user.universityVerified
        ? 'APPROVED'
        : (user.verificationStatus || 'NOT_SUBMITTED'),
    };
    if (studentCardUrl) updates.studentCardUrl = studentCardUrl;
    await user.update(updates);
  }

  return user;
}

async function getProfile(decodedToken) {
  const user = await User.findOne({ where: { firebaseUid: decodedToken.uid } });
  if (!user) return null;
  try {
    const rows = await sequelize.query(
      'SELECT profile_photo_storage_path FROM university_verification_requests WHERE user_id = :userId AND profile_photo_storage_path IS NOT NULL ORDER BY created_at DESC LIMIT 1',
      {
        replacements: { userId: user.id },
        type: sequelize.QueryTypes.SELECT,
      },
    );
    if (rows.length > 0 && rows[0].profile_photo_storage_path) {
      const filePath = rows[0].profile_photo_storage_path;
      if (fs.existsSync(filePath)) {
        const ext = path.extname(filePath).toLowerCase() === '.png'
            ? 'image/png'
            : 'image/jpeg';
        const base64 = fs.readFileSync(filePath).toString('base64');
        user.profilePhotoUrl = `data:${ext};base64,${base64}`;
      }
    }
  } catch (_) {}
  return user;
}

async function verifyUniversity(decodedToken) {
  await ensureSchema();
  if (decodedToken.email_verified !== true) {
    const error = new Error('Verify your email before continuing.');
    error.statusCode = 403;
    throw error;
  }

  const email = normalizeEmail(decodedToken.email);
  const derivedType = getAccountTypeFromEmail(email) || 'STUDENT';

  const [user, created] = await User.findOrCreate({
    where: { firebaseUid: decodedToken.uid },
    defaults: {
      firebaseUid: decodedToken.uid,
      fullName: decodedToken.name || email.split('@')[0],
      email,
      accountType: derivedType,
      university: '',
      emailVerified: true,
      universityVerified: false,
      role: 'PASSENGER',
      activeMode: 'PASSENGER',
    },
  });
  if (!created) {
    await user.update({ emailVerified: true });
  }
  return user;
}

async function approveUniversity(firebaseUid) {
  await ensureSchema();
  const user = await User.findOne({ where: { firebaseUid } });
  if (!user) {
    const error = new Error('User profile not found.');
    error.statusCode = 404;
    throw error;
  }
  await user.update({
    universityVerified: true,
    verificationStatus: 'APPROVED',
  });
  return user;
}

async function activateDriver(decodedToken, driverProfile) {
  await ensureSchema();
  const user = await getProfile(decodedToken);
  if (!user) {
    const error = new Error('User profile not found.');
    error.statusCode = 404;
    throw error;
  }
  if (!user.universityVerified) {
    const error = new Error('University verification is required before activating Driver Mode.');
    error.statusCode = 403;
    throw error;
  }

  if (typeof driverProfile?.vehicleId === 'string' && driverProfile.vehicleId.trim()) {
    const Vehicle = require('../../models/vehicle');
    const vehicle = await Vehicle.findOne({ where: {
      id: driverProfile.vehicleId, ownerId: user.id,
    } });
    if (!vehicle) {
      const error = new Error('Vehicle not found.');
      error.statusCode = 404;
      throw error;
    }
    await user.update({
      role: 'DRIVER',
      activeMode: 'DRIVER',
      driverProfile: {
        ...user.driverProfile,
        vehicleId: vehicle.id,
        vehicleBrand: vehicle.make,
        vehicleModel: vehicle.model,
        vehicleRegistration: vehicle.registrationNumber,
        availableSeats: vehicle.passengerCapacity,
      },
    });
    return user;
  }

  const requiredFields = [
    'drivingLicense',
    'vehicleBrand',
    'vehicleModel',
    'vehicleRegistration',
    'availableSeats',
  ];
  for (const field of requiredFields) {
    const value = driverProfile?.[field];
    if (value === undefined || value === null || String(value).trim() === '') {
      const error = new Error(`Driver information is missing: ${field}`);
      error.statusCode = 400;
      throw error;
    }
  }

  const availableSeats = Number(driverProfile.availableSeats);
  if (!Number.isInteger(availableSeats) || availableSeats < 1 || availableSeats > 8) {
    const error = new Error('Available seats must be a whole number between 1 and 8.');
    error.statusCode = 400;
    throw error;
  }

  await user.update({
    role: 'DRIVER',
    activeMode: 'DRIVER',
    driverProfile: {
      drivingLicense: String(driverProfile.drivingLicense).trim(),
      vehicleBrand: String(driverProfile.vehicleBrand).trim(),
      vehicleModel: String(driverProfile.vehicleModel).trim(),
      vehicleRegistration: String(driverProfile.vehicleRegistration).trim(),
      availableSeats,
    },
  });
  return user;
}

async function switchMode(decodedToken, activeMode) {
  await ensureSchema();
  const normalizedMode = String(activeMode || '').trim().toUpperCase();
  if (!['PASSENGER', 'DRIVER'].includes(normalizedMode)) {
    const error = new Error('Active mode must be PASSENGER or DRIVER.');
    error.statusCode = 400;
    throw error;
  }

  const user = await getProfile(decodedToken);
  if (!user) {
    const error = new Error('User profile not found.');
    error.statusCode = 404;
    throw error;
  }
  if (normalizedMode === 'DRIVER' && !user.universityVerified) {
    const error = new Error('University verification is required before activating Driver Mode.');
    error.statusCode = 403;
    throw error;
  }
  if (normalizedMode === 'DRIVER' && !user.driverProfile) {
    const error = new Error('Complete your driver information before activating Driver Mode.');
    error.statusCode = 403;
    throw error;
  }

  await user.update({ activeMode: normalizedMode });
  return user;
}

async function resolveLoginEmail(email) {
  await ensureSchema();
  const normalizedEmail = normalizeEmail(email);
  if (!normalizedEmail) {
    const error = new Error('Enter a valid email address.');
    error.statusCode = 400;
    throw error;
  }

  const personalUser = await User.findOne({ where: { email: normalizedEmail } });
  if (personalUser) {
    return { loginEmail: personalUser.email };
  }

  const universityUser = await User.findOne({ where: { universityEmail: normalizedEmail } });
  if (universityUser) {
    if (
      universityUser.universityEmailVerified === true &&
      universityUser.universityVerified === true &&
      universityUser.verificationStatus === 'APPROVED'
    ) {
      return { loginEmail: universityUser.email };
    }

    const error = new Error('This university email is not confirmed for login yet. Complete account validation first.');
    error.statusCode = 403;
    throw error;
  }

  try {
    const verificationService = require('../../modules/university-verification/verification.service');
    const pendingChallenge = await verificationService.UniversityEmailChallenge.findOne({
      where: {
        universityEmail: normalizedEmail,
        verified: { [Op.ne]: true },
      },
      order: [['created_at', 'DESC']],
    });
    if (pendingChallenge) {
      const error = new Error('This university email is not confirmed for login yet. Verify the OTP sent to this address first.');
      error.statusCode = 403;
      throw error;
    }
  } catch (error) {
    if (error.statusCode) throw error;
  }

  const error = new Error('No account is associated with this email address.');
  error.statusCode = 404;
  throw error;
}

async function markEmailVerified(decodedToken) {
  const user = await getProfile(decodedToken);
  if (user && decodedToken.email_verified === true) {
    await user.update({ emailVerified: true });
  }
  return user;
}

module.exports = {
  User,
  syncProfile,
  getProfile,
  markEmailVerified,
  verifyUniversity,
  approveUniversity,
  activateDriver,
  switchMode,
  resolveLoginEmail,
};
