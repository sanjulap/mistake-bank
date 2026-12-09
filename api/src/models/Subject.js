const mongoose = require('mongoose');
const syncFields = require('./plugins/syncFields');

const subjectSchema = new mongoose.Schema({
  name: {
    type: String,
    required: [true, 'Name is required'],
    trim: true,
    minlength: [2, 'Name must be at least 2 characters'],
    maxlength: [40, 'Name must be at most 40 characters'],
  },
  colorHex: {
    type: String,
    default: '#3F51B5',
    match: [/^#[0-9A-Fa-f]{6}$/, 'Colour must be a hex value like #3F51B5'],
  },
  examDate: { type: Date, default: null },
});

subjectSchema.plugin(syncFields);

module.exports = mongoose.model('Subject', subjectSchema);
