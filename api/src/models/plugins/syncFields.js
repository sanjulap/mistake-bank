const crypto = require('crypto');
const mongoose = require('mongoose');

// Adds the fields every syncable record needs. Used by Subject, Topic, Mistake and ReviewAttempt.
//  _id       – UUID string. The app generates it, so records created offline keep the same id after sync
//  userId    – owner. Every query filters by this
//  version   – increases by 1 on every change. Used to detect edit conflicts (409)
//  isDeleted – soft delete ("tombstone"), so other devices find out about deletes during sync
//  createdAt / updatedAt – server time. updatedAt drives the "changes since" sync pull
function syncFields(schema) {
  schema.add({
    _id: { type: String, default: () => crypto.randomUUID() },
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    version: { type: Number, default: 1, min: 1 },
    isDeleted: { type: Boolean, default: false },
  });

  schema.set('timestamps', true);
  schema.index({ userId: 1, updatedAt: 1 });

  schema.set('toJSON', {
    transform(doc, ret) {
      ret.id = ret._id;
      delete ret._id;
      delete ret.__v;
      delete ret.userId;
      return ret;
    },
  });
}

module.exports = syncFields;
