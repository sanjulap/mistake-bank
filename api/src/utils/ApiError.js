// A custom error type so controllers can throw errors with an HTTP status and a
// machine-readable code. The error middleware turns it into a consistent JSON body.
class ApiError extends Error {
  constructor(status, code, message, details) {
    super(message);
    this.status = status;
    this.code = code;
    this.details = details;
  }

  static badRequest(message, details) {
    return new ApiError(400, 'VALIDATION_ERROR', message, details);
  }
  static unauthorized(message = 'Authentication required') {
    return new ApiError(401, 'UNAUTHORIZED', message);
  }
  static notFound(message = 'Resource not found') {
    return new ApiError(404, 'NOT_FOUND', message);
  }
  static conflict(message, details) {
    return new ApiError(409, 'CONFLICT', message, details);
  }
  // Also 409, but a different code so the app can tell "name already used"
  // apart from "edited on another device".
  static duplicate(message) {
    return new ApiError(409, 'DUPLICATE', message);
  }
}

module.exports = ApiError;
