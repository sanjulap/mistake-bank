const ApiError = require('../utils/ApiError');
const { verifyToken } = require('../utils/jwt');

// Protects a route: expects "Authorization: Bearer <token>".
// On success sets req.userId so controllers only touch the caller's own data.
function requireAuth(req, res, next) {
  const header = req.headers.authorization || '';
  const [scheme, token] = header.split(' ');

  if (scheme !== 'Bearer' || !token) {
    return next(ApiError.unauthorized());
  }

  try {
    const payload = verifyToken(token);
    req.userId = payload.sub;
    next();
  } catch (err) {
    const message = err.name === 'TokenExpiredError' ? 'Session expired, please log in again' : 'Invalid token';
    next(ApiError.unauthorized(message));
  }
}

module.exports = requireAuth;
