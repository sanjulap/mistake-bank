const Subject = require('../models/Subject');
const Topic = require('../models/Topic');
const Mistake = require('../models/Mistake');
const ReviewAttempt = require('../models/ReviewAttempt');
const ApiError = require('../utils/ApiError');
const { pick, createForUser, findOwned, updateWithVersion, softDelete } = require('../utils/syncCrud');

const EDITABLE = ['name', 'colorHex', 'examDate'];
// Case-insensitive comparison, so "Physics" and "physics" count as the same name
const CASE_INSENSITIVE = { locale: 'en', strength: 2 };

async function ensureUniqueName(userId, name, exceptId) {
  const filter = { userId, isDeleted: false, name: name.trim() };
  if (exceptId) filter._id = { $ne: exceptId };
  const taken = await Subject.exists(filter).collation(CASE_INSENSITIVE);
  if (taken) throw ApiError.duplicate(`You already have a subject called "${name.trim()}"`);
}

// GET /subjects
async function list(req, res) {
  const subjects = await Subject.find({ userId: req.userId, isDeleted: false })
    .collation(CASE_INSENSITIVE)
    .sort({ name: 1 });
  res.json({ data: subjects });
}

// GET /subjects/:id
async function getOne(req, res) {
  res.json({ data: await findOwned(Subject, req.userId, req.params.id) });
}

// POST /subjects
async function create(req, res) {
  const data = pick(req.body, EDITABLE);
  const { doc, created } = await createForUser(Subject, req.userId, req.body.id, data, () =>
    ensureUniqueName(req.userId, data.name),
  );
  res.status(created ? 201 : 200).json({ data: doc });
}

// PUT /subjects/:id   body must include the "version" the edit was based on
async function update(req, res) {
  const changes = pick(req.body, EDITABLE);
  await ensureUniqueName(req.userId, changes.name, req.params.id);
  const doc = await updateWithVersion(Subject, req.userId, req.params.id, req.body.version, changes);
  res.json({ data: doc });
}

// DELETE /subjects/:id?version=N
// Soft-deletes the subject and everything under it: topics, mistakes and their reviews.
async function remove(req, res) {
  const doc = await softDelete(Subject, req.userId, req.params.id, req.query.version);
  const tombstone = { $set: { isDeleted: true }, $inc: { version: 1 } };
  const owned = { userId: req.userId, isDeleted: false };

  const mistakeIds = await Mistake.find({ ...owned, subjectId: doc.id }).distinct('_id');
  await Topic.updateMany({ ...owned, subjectId: doc.id }, tombstone);
  await Mistake.updateMany({ ...owned, subjectId: doc.id }, tombstone);
  await ReviewAttempt.updateMany({ ...owned, mistakeId: { $in: mistakeIds } }, tombstone);

  res.json({ data: doc });
}

module.exports = { list, getOne, create, update, remove };
