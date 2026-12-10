const express = require('express');
const { body, query } = require('express-validator');
const validate = require('../middleware/validate');
const requireAuth = require('../middleware/auth');
const { idParam, optionalBodyId, versionBody, versionQuery } = require('../validators/common');
const { MISTAKE_TYPES, STATUSES } = require('../models/Mistake');
const { RESULTS } = require('../utils/srs');
const mistakes = require('../controllers/mistake.controller');
const reviews = require('../controllers/review.controller');

const router = express.Router();
router.use(requireAuth);

const FIVE_MINUTES = 5 * 60 * 1000;

const mistakeRules = () => [
  body('subjectId').isUUID().withMessage('subjectId must be a valid UUID'),
  body('topicId').optional({ values: 'null' }).isUUID().withMessage('topicId must be a valid UUID'),
  body('title', 'Title must be 3-120 characters').isString().bail().trim().isLength({ min: 3, max: 120 }),
  body('question', 'Question is required (max 2000 characters)').isString().bail().trim().isLength({ min: 1, max: 2000 }),
  body('myAnswer', 'Your answer must be at most 2000 characters').optional().isString().bail().trim().isLength({ max: 2000 }),
  body('correctAnswer', 'Correct answer is required (max 2000 characters)').isString().bail().trim().isLength({ min: 1, max: 2000 }),
  body('mistakeType').isIn(MISTAKE_TYPES).withMessage(`Mistake type must be one of: ${MISTAKE_TYPES.join(', ')}`),
  body('source', 'Source must be at most 120 characters').optional().isString().bail().trim().isLength({ max: 120 }),
  body('severity').optional().isInt({ min: 1, max: 3 }).withMessage('Severity must be 1, 2 or 3').toInt(),
  body('fixNote', 'Fix note must be at most 1000 characters').optional().isString().bail().trim().isLength({ max: 1000 }),
  body('status').optional().isIn(STATUSES).withMessage(`Status must be one of: ${STATUSES.join(', ')}`),
];

const listRules = () => [
  query('subjectId').optional().isUUID().withMessage('subjectId must be a valid UUID'),
  query('topicId').optional().isUUID().withMessage('topicId must be a valid UUID'),
  query('type').optional().isIn(MISTAKE_TYPES).withMessage('Unknown mistake type'),
  query('status').optional().isIn(STATUSES).withMessage('Unknown status'),
  query('q').optional().isString().isLength({ max: 100 }).withMessage('Search text must be at most 100 characters'),
  query('due').optional().isBoolean().withMessage('due must be true or false').toBoolean(),
  query('sort').optional().isIn(['newest', 'oldest', 'nextReview', 'severity']).withMessage('Unknown sort'),
];

const reviewRules = () => [
  optionalBodyId(),
  body('result').isIn(RESULTS).withMessage(`Result must be one of: ${RESULTS.join(', ')}`),
  body('reviewedAt')
    .optional()
    .isISO8601()
    .withMessage('reviewedAt must be a valid date (ISO 8601)')
    .bail()
    .custom((v) => new Date(v).getTime() <= Date.now() + FIVE_MINUTES)
    .withMessage('reviewedAt cannot be in the future'),
];

router.get('/', listRules(), validate, mistakes.list);
router.get('/:id', [idParam()], validate, mistakes.getOne);
router.post('/', [optionalBodyId(), ...mistakeRules()], validate, mistakes.create);
router.put('/:id', [idParam(), versionBody(), ...mistakeRules()], validate, mistakes.update);
router.delete('/:id', [idParam(), versionQuery()], validate, mistakes.remove);

// Reviews belong to a mistake
router.get('/:id/reviews', [idParam()], validate, reviews.listForMistake);
router.post('/:id/reviews', [idParam(), ...reviewRules()], validate, reviews.create);

module.exports = router;
