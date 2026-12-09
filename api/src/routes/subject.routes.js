const express = require('express');
const { body } = require('express-validator');
const validate = require('../middleware/validate');
const requireAuth = require('../middleware/auth');
const { idParam, optionalBodyId, versionBody, versionQuery } = require('../validators/common');
const subjects = require('../controllers/subject.controller');

const router = express.Router();
router.use(requireAuth);

const subjectRules = () => [
  body('name').isString().trim().isLength({ min: 2, max: 40 }).withMessage('Name must be 2-40 characters'),
  body('colorHex')
    .optional()
    .matches(/^#[0-9A-Fa-f]{6}$/)
    .withMessage('Colour must be a hex value like #3F51B5'),
  body('examDate')
    .optional({ values: 'null' })
    .isISO8601()
    .withMessage('Exam date must be a valid date (ISO 8601)'),
];

router.get('/', subjects.list);
router.get('/:id', [idParam()], validate, subjects.getOne);
router.post('/', [optionalBodyId(), ...subjectRules()], validate, subjects.create);
router.put('/:id', [idParam(), versionBody(), ...subjectRules()], validate, subjects.update);
router.delete('/:id', [idParam(), versionQuery()], validate, subjects.remove);

module.exports = router;
