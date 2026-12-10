const Mistake = require('../models/Mistake');
const ReviewAttempt = require('../models/ReviewAttempt');
const ApiError = require('../utils/ApiError');
const { findOwned } = require('../utils/syncCrud');
const srs = require('../utils/srs');

const MAX_RETRIES = 3;

// The mistake's schedule exactly as it is now. Used as the condition of the update.
const scheduleOf = (m) => ({ box: m.box, status: m.status, reviewCount: m.reviewCount });

// GET /mistakes/:id/reviews   newest first
async function listForMistake(req, res) {
  await findOwned(Mistake, req.userId, req.params.id);
  const reviews = await ReviewAttempt.find({
    userId: req.userId,
    mistakeId: req.params.id,
    isDeleted: false,
  }).sort({ reviewedAt: -1 });
  res.json({ data: reviews });
}

// POST /mistakes/:id/reviews   body: { id?, result, reviewedAt? }
// Records a review and moves the mistake to its next box.
async function create(req, res) {
  const { id, result } = req.body;
  const reviewedAt = req.body.reviewedAt ? new Date(req.body.reviewedAt) : new Date();

  // Same review sent again (sync retry)? Return what we already have.
  if (id) {
    const existing = await ReviewAttempt.findOne({ _id: id, userId: req.userId });
    if (existing) {
      const mistake = await Mistake.findOne({ _id: existing.mistakeId, userId: req.userId });
      return res.status(200).json({ data: { review: existing, mistake } });
    }
  }

  for (let attempt = 0; attempt < MAX_RETRIES; attempt++) {
    // 1. Read the current schedule and work out the next one
    const mistake = await findOwned(Mistake, req.userId, req.params.id);
    const next = srs.nextState(mistake.box, mistake.status, result);

    // 2. Save the review event (its unique id stops duplicates)
    const review = await ReviewAttempt.create({
      ...(id && { _id: id }),
      userId: req.userId,
      mistakeId: mistake.id,
      result,
      reviewedAt,
      boxBefore: mistake.box,
      boxAfter: next.box,
      statusBefore: mistake.status,
      statusAfter: next.status,
      nextReviewAtBefore: mistake.nextReviewAt,
      lastReviewedAtBefore: mistake.lastReviewedAt,
    });

    // 3. Update the mistake ONLY if nobody changed its schedule since step 1.
    //    `version` is not touched: reviews must not cause edit conflicts.
    const lastReviewedAt =
      mistake.lastReviewedAt && mistake.lastReviewedAt > reviewedAt ? mistake.lastReviewedAt : reviewedAt;
    const updated = await Mistake.findOneAndUpdate(
      { _id: mistake.id, userId: req.userId, isDeleted: false, ...scheduleOf(mistake) },
      {
        $set: {
          box: next.box,
          status: next.status,
          nextReviewAt: srs.nextReviewAt(reviewedAt, next.box),
          lastReviewedAt,
        },
        $inc: { reviewCount: 1 },
      },
      { returnDocument: 'after' },
    );

    if (updated) {
      return res.status(201).json({ data: { review, mistake: updated } });
    }

    // Another review got in between steps 1 and 3: remove our event and try again
    await ReviewAttempt.deleteOne({ _id: review.id });
  }

  throw ApiError.conflict('The mistake is being reviewed elsewhere, please try again');
}

// DELETE /reviews/:id   Undo a review (only the most recent one for that mistake)
async function undo(req, res) {
  const review = await ReviewAttempt.findOne({ _id: req.params.id, userId: req.userId });
  if (!review) throw ApiError.notFound('Review not found');
  if (review.isDeleted) return res.json({ data: { review } }); // already undone

  const newer = await ReviewAttempt.exists({
    userId: req.userId,
    mistakeId: review.mistakeId,
    isDeleted: false,
    createdAt: { $gt: review.createdAt },
  });
  if (newer) throw ApiError.conflict('Only the most recent review can be undone');

  // Put the schedule back to how it was before this review
  const mistake = await Mistake.findOneAndUpdate(
    {
      _id: review.mistakeId,
      userId: req.userId,
      isDeleted: false,
      box: review.boxAfter,
      status: review.statusAfter,
    },
    {
      $set: {
        box: review.boxBefore,
        status: review.statusBefore,
        nextReviewAt: review.nextReviewAtBefore,
        lastReviewedAt: review.lastReviewedAtBefore,
      },
      $inc: { reviewCount: -1 },
    },
    { returnDocument: 'after' },
  );
  if (!mistake) throw ApiError.conflict('The mistake has changed since this review, so it cannot be undone');

  review.isDeleted = true;
  review.version += 1;
  await review.save();

  res.json({ data: { review, mistake } });
}

module.exports = { listForMistake, create, undo };
