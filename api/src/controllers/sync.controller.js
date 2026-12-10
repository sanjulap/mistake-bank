const Subject = require('../models/Subject');
const Topic = require('../models/Topic');
const Mistake = require('../models/Mistake');
const ReviewAttempt = require('../models/ReviewAttempt');
const config = require('../config/env');

// GET /sync/changes?since=<serverTime from the previous pull>
//
// The "pull" half of sync. (The "push" half is the app replaying its outbox
// through the normal POST / PUT / DELETE endpoints.)
//
// - No `since` (first login on a device): full download of live records only.
// - With `since`: everything that changed after that time, INCLUDING deleted
//   records (tombstones), so the app can remove them locally.
//
// The response's `serverTime` is what the app sends as `since` next time.
// It is taken BEFORE the queries run, and the next pull starts a little earlier
// (syncOverlapMs). A write that was in progress while we queried is then picked
// up next time instead of being missed. Getting a record twice is harmless,
// because the app saves by id (upsert).
async function changes(req, res) {
  const serverTime = new Date();
  const filter = { userId: req.userId };

  if (req.query.since) {
    filter.updatedAt = { $gte: new Date(new Date(req.query.since).getTime() - config.syncOverlapMs) };
  } else {
    filter.isDeleted = false;
  }

  const [subjects, topics, mistakes, reviews] = await Promise.all([
    Subject.find(filter).sort({ updatedAt: 1 }),
    Topic.find(filter).sort({ updatedAt: 1 }),
    Mistake.find(filter).sort({ updatedAt: 1 }),
    ReviewAttempt.find(filter).sort({ updatedAt: 1 }),
  ]);

  res.json({
    data: { serverTime, fullSync: !req.query.since, subjects, topics, mistakes, reviews },
  });
}

module.exports = { changes };
