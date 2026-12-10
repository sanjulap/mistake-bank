const express = require('express');
const { query } = require('express-validator');
const validate = require('../middleware/validate');
const requireAuth = require('../middleware/auth');
const sync = require('../controllers/sync.controller');

const router = express.Router();
router.use(requireAuth);

const FIVE_MINUTES = 5 * 60 * 1000;

router.get(
  '/changes',
  [
    query('since')
      .optional()
      .isISO8601()
      .withMessage('since must be a valid date (ISO 8601)')
      .bail()
      .custom((v) => new Date(v).getTime() <= Date.now() + FIVE_MINUTES)
      .withMessage('since cannot be in the future'),
  ],
  validate,
  sync.changes,
);

module.exports = router;
