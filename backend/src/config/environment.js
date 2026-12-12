require('dotenv').config();

module.exports = {
  nodeEnv: process.env.NODE_ENV || 'development',
  port: Number(process.env.PORT || 3000),
  databaseUrl: process.env.MYSQL_URL || process.env.DATABASE_URL,
  clientOrigin: process.env.CLIENT_ORIGIN || '*',
  osrmBaseUrl: process.env.SMARTCAR_OSRM_URL || 'https://router.project-osrm.org',
  googleApplicationCredentials: process.env.GOOGLE_APPLICATION_CREDENTIALS,
  universityName: process.env.UNIVERSITY_NAME || 'Universite Ibn Zohr',
  studentEmailDomain: process.env.STUDENT_EMAIL_DOMAIN || 'edu.uiz.ac.ma',
  staffEmailDomain: process.env.STAFF_EMAIL_DOMAIN || 'uiz.ac.ma',
  firebase: {
    projectId: process.env.FIREBASE_PROJECT_ID,
    clientEmail: process.env.FIREBASE_CLIENT_EMAIL,
    privateKey: process.env.FIREBASE_PRIVATE_KEY
      ? process.env.FIREBASE_PRIVATE_KEY.replace(/\\n/g, '\n')
      : undefined,
  },
};
