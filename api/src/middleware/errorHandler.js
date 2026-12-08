const ApiError = require('../utils/ApiError');

// 404 for any route that did not match.
function notFound(req, res, next) {
  next(ApiError.notFound(`Route not found: ${req.method} ${req.originalUrl}`));
}

// Central error handler. Every error response has the same shape:
// { error: { code, message, details? } }
// eslint-disable-next-line no-unused-vars
function errorHandler(err, req, res, next) {
  let status = err.status || 500;
  let code = err.code || 'INTERNAL_ERROR';
  let message = err.message || 'Something went wrong';
  let details = err.details;

  // Mongoose schema validation failed
  if (err.name === 'ValidationError') {
    status = 400;
    code = 'VALIDATION_ERROR';
    message = 'Invalid data';
    details = Object.values(err.errors).map((e) => ({ field: e.path, message: e.message }));
  }
  // Duplicate unique key (e.g. email already registered)
  if (err.code === 11000) {
    status = 409;
    code = 'DUPLICATE';
    message = `Duplicate value for: ${Object.keys(err.keyValue || {}).join(', ')}`;
  }
  // Malformed JSON body
  if (err.type === 'entity.parse.failed') {
    status = 400;
    code = 'INVALID_JSON';
    message = 'Request body is not valid JSON';
  }

  if (status >= 500) console.error(err);
  res.status(status).json({ error: { code, message, ...(details && { details }) } });
}

module.exports = { notFound, errorHandler };
