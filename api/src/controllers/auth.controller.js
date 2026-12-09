const bcrypt = require('bcryptjs');
const User = require('../models/User');
const ApiError = require('../utils/ApiError');
const { signToken } = require('../utils/jwt');

const SALT_ROUNDS = 10;

// POST /api/v1/auth/register
async function register(req, res) {
  const { name, email, password } = req.body;

  const exists = await User.exists({ email: email.toLowerCase() });
  if (exists) {
    throw ApiError.conflict('An account with this email already exists');
  }

  const passwordHash = await bcrypt.hash(password, SALT_ROUNDS);
  const user = await User.create({ name, email, passwordHash });

  res.status(201).json({ token: signToken(user.id), user });
}

// POST /api/v1/auth/login
async function login(req, res) {
  const { email, password } = req.body;

  const user = await User.findOne({ email: email.toLowerCase() }).select('+passwordHash');
  const ok = user && (await bcrypt.compare(password, user.passwordHash));

  // Same message for "no such user" and "wrong password" so attackers can't find valid emails
  if (!ok) {
    throw ApiError.unauthorized('Invalid email or password');
  }

  res.json({ token: signToken(user.id), user });
}

// GET /api/v1/auth/me
async function me(req, res) {
  const user = await User.findById(req.userId);
  if (!user) throw ApiError.unauthorized('User no longer exists');
  res.json({ user });
}

module.exports = { register, login, me };
