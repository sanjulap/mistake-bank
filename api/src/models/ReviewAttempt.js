const mongoose = require('mongoose');
const syncFields = require('./plugins/syncFields');
const { RESULTS } = require('../utils/srs');

// One review of one mistake. Reviews are events: they are created and can be
// undone (soft delete), but never edited. The "...Before" fields save the
// mistake's schedule from before the review, so an undo can restore it exactly.
const reviewAttemptSchema = new mongoose.Schema({
  mistakeId: { type: String, ref: 'Mistake', required: true, index: true },
  result: { type: String, enum: RESULTS, required: true },
  reviewedAt: { type: Date, required: true },
  boxBefore: { type: Number, required: true },
  boxAfter: { type: Number, required: true },
  statusBefore: { type: String, required: true },
  statusAfter: { type: String, required: true },
  nextReviewAtBefore: { type: Date, default: null },
  lastReviewedAtBefore: { type: Date, default: null },
});

reviewAttemptSchema.plugin(syncFields);

module.exports = mongoose.model('ReviewAttempt', reviewAttemptSchema);
