const Subject = require('../models/Subject');
const Topic = require('../models/Topic');
const Mistake = require('../models/Mistake');
const ApiError = require('../utils/ApiError');
const { pick, createForUser, findOwned, updateWithVersion, softDelete } = require('../utils/syncCrud');

const EDITABLE = ['subjectId', 'name'];
const CASE_INSENSITIVE = { locale: 'en', strength: 2 };

// The parent subject must belong to this user and must not be deleted
async function ensureSubjectExists(userId, subjectId) {
  const ok = await Subject.exists({ _id: subjectId, userId, isDeleted: false });
  if (!ok) throw ApiError.badRequest('Invalid data', [{ field: 'subjectId', message: 'Subject not found' }]);
}

async function ensureUniqueName(userId, subjectId, name, exceptId) {
  const filter = { userId, subjectId, isDeleted: false, name: name.trim() };
  if (exceptId) filter._id = { $ne: exceptId };
  const taken = await Topic.exists(filter).collation(CASE_INSENSITIVE);
  if (taken) throw ApiError.duplicate(`This subject already has a topic called "${name.trim()}"`);
}

// GET /topics?subjectId=...
async function list(req, res) {
  const filter = { userId: req.userId, isDeleted: false };
  if (req.query.subjectId) filter.subjectId = req.query.subjectId;
  const topics = await Topic.find(filter).collation(CASE_INSENSITIVE).sort({ name: 1 });
  res.json({ data: topics });
}

// GET /topics/:id
async function getOne(req, res) {
  res.json({ data: await findOwned(Topic, req.userId, req.params.id) });
}

// POST /topics
async function create(req, res) {
  const data = pick(req.body, EDITABLE);
  const { doc, created } = await createForUser(Topic, req.userId, req.body.id, data, async () => {
    await ensureSubjectExists(req.userId, data.subjectId);
    await ensureUniqueName(req.userId, data.subjectId, data.name);
  });
  res.status(created ? 201 : 200).json({ data: doc });
}

// PUT /topics/:id   (a topic can also be moved to another subject)
async function update(req, res) {
  const changes = pick(req.body, EDITABLE);
  await ensureSubjectExists(req.userId, changes.subjectId);
  await ensureUniqueName(req.userId, changes.subjectId, changes.name, req.params.id);
  const doc = await updateWithVersion(Topic, req.userId, req.params.id, req.body.version, changes);
  res.json({ data: doc });
}

// DELETE /topics/:id?version=N
// The topic's mistakes are kept (they still belong to the subject); they just lose the topic.
async function remove(req, res) {
  const doc = await softDelete(Topic, req.userId, req.params.id, req.query.version);
  await Mistake.updateMany(
    { userId: req.userId, topicId: doc.id, isDeleted: false },
    { $set: { topicId: null } },
  );
  res.json({ data: doc });
}

module.exports = { list, getOne, create, update, remove };
