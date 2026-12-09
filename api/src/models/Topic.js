const mongoose = require('mongoose');
const syncFields = require('./plugins/syncFields');

const topicSchema = new mongoose.Schema({
  subjectId: { type: String, ref: 'Subject', required: [true, 'Subject is required'], index: true },
  name: {
    type: String,
    required: [true, 'Name is required'],
    trim: true,
    minlength: [1, 'Name is required'],
    maxlength: [60, 'Name must be at most 60 characters'],
  },
});

topicSchema.plugin(syncFields);

module.exports = mongoose.model('Topic', topicSchema);
