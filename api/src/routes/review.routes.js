const express = require('express');
const validate = require('../middleware/validate');
const requireAuth = require('../middleware/auth');
const { idParam } = require('../validators/common');
const reviews = require('../controllers/review.controller');

const router = express.Router();
router.use(requireAuth);

// Undo a review
router.delete('/:id', [idParam()], validate, reviews.undo);

module.exports = router;
