const express = require('express');
const { body } = require('express-validator');
const validate = require('../middleware/validate');
const requireAuth = require('../middleware/auth');
const auth = require('../controllers/auth.controller');

const router = express.Router();

// Functions, not shared objects: express-validator chains are mutable, so each
// route needs its own fresh chain.
const emailRule = () => body('email').trim().isEmail().withMessage('A valid email is required');
const passwordRule = () => body('password').isString().withMessage('Password is required');

router.post(
  '/register',
  [
    body('name').trim().isLength({ min: 2, max: 60 }).withMessage('Name must be 2-60 characters'),
    emailRule(),
    passwordRule()
      .isLength({ min: 8 })
      .withMessage('Password must be at least 8 characters')
      .bail()
      .matches(/\d/)
      .withMessage('Password must contain a number'),
  ],
  validate,
  auth.register,
);

router.post('/login', [emailRule(), passwordRule().notEmpty()], validate, auth.login);

router.get('/me', requireAuth, auth.me);

module.exports = router;
