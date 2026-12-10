const mongoose = require('mongoose');
const syncFields = require('./plugins/syncFields');
const { MAX_BOX, nextReviewAt } = require('../utils/srs');

const MISTAKE_TYPES = ['careless', 'concept', 'misread', 'time', 'formula', 'other'];
const STATUSES = ['active', 'mastered'];

const mistakeSchema = new mongoose.Schema({
  // --- Content the user writes (protected by `version`) ---
  subjectId: { type: String, ref: 'Subject', required: [true, 'Subject is required'], index: true },
  topicId: { type: String, ref: 'Topic', default: null },
  title: {
    type: String,
    required: [true, 'Title is required'],
    trim: true,
    minlength: [3, 'Title must be at least 3 characters'],
    maxlength: [120, 'Title must be at most 120 characters'],
  },
  question: { type: String, required: [true, 'Question is required'], trim: true, maxlength: 2000 },
  myAnswer: { type: String, trim: true, maxlength: 2000, default: '' },
  correctAnswer: { type: String, required: [true, 'Correct answer is required'], trim: true, maxlength: 2000 },
  mistakeType: {
    type: String,
    required: [true, 'Mistake type is required'],
    enum: { values: MISTAKE_TYPES, message: 'Mistake type must be one of: ' + MISTAKE_TYPES.join(', ') },
  },
  source: { type: String, trim: true, maxlength: 120, default: '' },
  severity: { type: Number, min: 1, max: 3, default: 2 },
  fixNote: { type: String, trim: true, maxlength: 1000, default: '' },
  status: { type: String, enum: STATUSES, default: 'active' },

  // --- Review schedule (changed only by review events, NOT by PUT) ---
  box: { type: Number, min: 0, max: MAX_BOX, default: 0 },
  nextReviewAt: { type: Date, default: () => nextReviewAt(new Date(), 0) },
  lastReviewedAt: { type: Date, default: null },
  reviewCount: { type: Number, min: 0, default: 0 },
});

mistakeSchema.plugin(syncFields);
// Speeds up the "due for review" query
mistakeSchema.index({ userId: 1, status: 1, nextReviewAt: 1 });

const Mistake = mongoose.model('Mistake', mistakeSchema);
module.exports = Mistake;
module.exports.MISTAKE_TYPES = MISTAKE_TYPES;
module.exports.STATUSES = STATUSES;
