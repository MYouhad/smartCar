const { QueryTypes } = require('sequelize');
const fs = require('node:fs/promises');
const db = require('../../config/database');

module.exports = async function approvedPhoto(driverId) {
  const [profile] = await db.query(
    "SELECT profile_photo_storage_path AS photo FROM university_verification_requests WHERE user_id = :id AND status = 'approved' ORDER BY created_at DESC LIMIT 1",
    { replacements: { id: driverId }, type: QueryTypes.SELECT });
  if (profile?.photo) {
    const bytes = await fs.readFile(profile.photo).catch(() => null);
    if (bytes) return bytes.toString('base64');
  }
  return null;
};
