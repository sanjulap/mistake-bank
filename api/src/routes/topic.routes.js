const express = require('express');
const { body, query } = require('express-validator');
const validate = require('../middleware/validate');
const requireAuth = require('../middleware/auth');
const { idParam, optionalBodyId, versionBody, versionQuery } = require('../validators/common');
const topics = require('../controllers/topic.controller');

const router = express.Router();
router.use(requireAuth);

const topicRules = () => [
  body('subjectId').isUUID().withMessage('subjectId must be a valid UUID'),
  body('name').isString().trim().isLength({ min: 1, max: 60 }).withMessage('Name must be 1-60 characters'),
];

router.get(
  '/',
  [query('subjectId').optional().isUUID().withMessage('subjectId must be a valid UUID')],
  validate,
  topics.list,
);
router.get('/:id', [idParam()], validate, topics.getOne);
router.post('/', [optionalBodyId(), ...topicRules()], validate, topics.create);
router.put('/:id', [idParam(), versionBody(), ...topicRules()], validate, topics.update);
router.delete('/:id', [idParam(), versionQuery()], validate, topics.remove);

module.exports = router;
