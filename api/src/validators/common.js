// Reusable validation rules. These are functions, so every route gets a fresh chain
// (express-validator chains are mutable
const { body, param, query } = require('express-validator');

const idParam = () => param('id').isUUID().withMessage('id must be a valid UUID');

// Optional on create: the app normally sends its own UUID, otherwise the server makes one
const optionalBodyId = () => body('id').optional().isUUID().withMessage('id must be a valid UUID');

// Required on PUT: the version the edit was based on (used for conflict detection)
const versionBody = () =>
  body('version').isInt({ min: 1 }).withMessage('version is required and must be a positive integer').toInt();

// Optional on DELETE: ?version=N
const versionQuery = () =>
  query('version').optional().isInt({ min: 1 }).withMessage('version must be a positive integer').toInt();

module.exports = { idParam, optionalBodyId, versionBody, versionQuery };
