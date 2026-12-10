// Loads environment variables once and exposes them as a typed config object.
require('dotenv').config({ quiet: true });

const required = ['MONGODB_URI', 'JWT_SECRET'];
for (const key of required) {
  if (!process.env[key]) {
    throw new Error(`Missing required environment variable: ${key}`);
  }
}

module.exports = {
  port: Number(process.env.PORT) || 3000,
  mongoUri: process.env.MONGODB_URI,
  jwtSecret: process.env.JWT_SECRET,
  jwtExpiresIn: process.env.JWT_EXPIRES_IN || '7d',
  // How far back each "changes since" pull overlaps the previous one
  syncOverlapMs: process.env.SYNC_OVERLAP_MS !== undefined ? Number(process.env.SYNC_OVERLAP_MS) : 60 * 1000,
};
