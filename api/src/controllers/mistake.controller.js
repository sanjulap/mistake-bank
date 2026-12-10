const Subject = require('../models/Subject');
const Topic = require('../models/Topic');
const Mistake = require('../models/Mistake');
const ReviewAttempt = require('../models/ReviewAttempt');
const ApiError = require('../utils/ApiError');
const { pick, createForUser, findOwned, updateWithVersion, softDelete } = require('../utils/syncCrud');

// Fields the user can edit. The review schedule (box, nextReviewAt...) is NOT here:
// only review events change it.
const EDITABLE = [
  'subjectId', 'topicId', 'title', 'question', 'myAnswer', 'correctAnswer',
  'mistakeType', 'source', 'severity', 'fixNote', 'status',
];

const SORTS = {
  newest: { createdAt: -1 },
  oldest: { createdAt: 1 },
  nextReview: { nextReviewAt: 1 },
  severity: { severity: -1, createdAt: -1 },
};

// Subject must be the user's; if a topic is given, it must belong to that subject
async function ensureParents(userId, subjectId, topicId) {
  const subjectOk = await Subject.exists({ _id: subjectId, userId, isDeleted: false });
  if (!subjectOk) {
    throw ApiError.badRequest('Invalid data', [{ field: 'subjectId', message: 'Subject not found' }]);
  }
  if (topicId) {
    const topicOk = await Topic.exists({ _id: topicId, userId, subjectId, isDeleted: false });
    if (!topicOk) {
      throw ApiError.badRequest('Invalid data', [{ field: 'topicId', message: 'Topic not found in this subject' }]);
    }
  }
}

// Escape regex special characters so a search for "a+b" doesn't break the query
const escapeRegex = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// GET /mistakes?subjectId=&topicId=&type=&status=&q=&due=true&sort=newest
async function list(req, res) {
  const { subjectId, topicId, type, status, q, due, sort } = req.query;
  const filter = { userId: req.userId, isDeleted: false };

  if (subjectId) filter.subjectId = subjectId;
  if (topicId) filter.topicId = topicId;
  if (type) filter.mistakeType = type;
  if (status) filter.status = status;
  if (due) {
    filter.status = 'active';
    filter.nextReviewAt = { $lte: new Date() };
  }
  if (q) {
    const rx = new RegExp(escapeRegex(q), 'i');
    filter.$or = [{ title: rx }, { question: rx }, { source: rx }, { fixNote: rx }];
  }

  const mistakes = await Mistake.find(filter).sort(SORTS[sort] || SORTS.newest);
  res.json({ data: mistakes });
}

// GET /mistakes/:id
async function getOne(req, res) {
  res.json({ data: await findOwned(Mistake, req.userId, req.params.id) });
}

// POST /mistakes
async function create(req, res) {
  const data = pick(req.body, EDITABLE);
  const { doc, created } = await createForUser(Mistake, req.userId, req.body.id, data, () =>
    ensureParents(req.userId, data.subjectId, data.topicId),
  );
  res.status(created ? 201 : 200).json({ data: doc });
}

// PUT /mistakes/:id   body includes "version"
async function update(req, res) {
  const changes = pick(req.body, EDITABLE);
  if (changes.topicId === undefined) changes.topicId = null; // PUT replaces: no topic sent = no topic
  await ensureParents(req.userId, changes.subjectId, changes.topicId);

  // Moving a mastered mistake back to "active" makes it due again straight away
  const current = await findOwned(Mistake, req.userId, req.params.id);
  if (current.status === 'mastered' && changes.status === 'active') {
    changes.nextReviewAt = new Date();
  }

  const doc = await updateWithVersion(Mistake, req.userId, req.params.id, req.body.version, changes);
  res.json({ data: doc });
}

// DELETE /mistakes/:id?version=N   (also soft-deletes its reviews)
async function remove(req, res) {
  const doc = await softDelete(Mistake, req.userId, req.params.id, req.query.version);
  await ReviewAttempt.updateMany(
    { userId: req.userId, mistakeId: doc.id, isDeleted: false },
    { $set: { isDeleted: true }, $inc: { version: 1 } },
  );
  res.json({ data: doc });
}

module.exports = { list, getOne, create, update, remove };
