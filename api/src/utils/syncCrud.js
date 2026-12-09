// Shared create / update / delete logic for syncable models.
// Every operation is scoped to the logged-in user and checks the record's version.
const ApiError = require('./ApiError');

// Copy only the allowed keys that are present, so a client can't set userId, version, isDeleted, etc.
function pick(source, keys) {
  const out = {};
  for (const key of keys) {
    if (source[key] !== undefined) out[key] = source[key];
  }
  return out;
}

// Create a record. If the app sends an id that already exists for this user,
// return the existing record instead of failing. A sync retry after a lost
// response then doesn't create duplicates (the request is idempotent).
// beforeCreate (optional) runs extra checks, e.g. unique names, only when a new record is really created.
async function createForUser(Model, userId, id, data, beforeCreate) {
  if (id) {
    const existing = await Model.findById(id);
    if (existing) {
      if (existing.userId.toString() !== userId) throw ApiError.conflict('This id is already in use');
      return { doc: existing, created: false };
    }
  }
  if (beforeCreate) await beforeCreate();
  const doc = await Model.create({ ...data, ...(id && { _id: id }), userId });
  return { doc, created: true };
}

async function findOwned(Model, userId, id) {
  const doc = await Model.findOne({ _id: id, userId, isDeleted: false });
  if (!doc) throw ApiError.notFound(`${Model.modelName} not found`);
  return doc;
}

// Optimistic locking: the update only succeeds if the record still has the version
// the app based its edit on. The check and the update are ONE atomic MongoDB
// operation, so two requests can't both pass the check.
async function updateWithVersion(Model, userId, id, baseVersion, changes) {
  const updated = await Model.findOneAndUpdate(
    { _id: id, userId, isDeleted: false, version: baseVersion },
    { $set: changes, $inc: { version: 1 } },
    { returnDocument: 'after', runValidators: true },
  );
  if (updated) return updated;
  throw await explainFailure(Model, userId, id);
}

// Soft delete. If baseVersion is given, it must match (same conflict rule as update).
// Deleting something already deleted succeeds, so sync retries are safe.
async function softDelete(Model, userId, id, baseVersion) {
  const filter = { _id: id, userId, isDeleted: false };
  if (baseVersion !== undefined) filter.version = baseVersion;

  const deleted = await Model.findOneAndUpdate(
    filter,
    { $set: { isDeleted: true }, $inc: { version: 1 } },
    { returnDocument: 'after' },
  );
  if (deleted) return deleted;

  const current = await Model.findOne({ _id: id, userId });
  if (current && current.isDeleted) return current;
  throw await explainFailure(Model, userId, id);
}

// Work out why an update or delete matched nothing: the record doesn't exist (404),
// or its version moved on because it was changed or deleted elsewhere (409).
// The 409 includes the server's copy so the app can show both versions to the user.
async function explainFailure(Model, userId, id) {
  const current = await Model.findOne({ _id: id, userId });
  if (!current) return ApiError.notFound(`${Model.modelName} not found`);
  return ApiError.conflict(`${Model.modelName} was changed on another device`, { server: current });
}

module.exports = { pick, createForUser, findOwned, updateWithVersion, softDelete };
