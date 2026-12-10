// Spaced repetition using Leitner boxes.
// A mistake starts in box 0. Each review moves it:
//   got    -> next box (box 5 + got = mastered)
//   partly -> stays in the same box
//   missed -> back to box 0
// The box decides how many days until the next review.
// The app has the same rules in Dart, so reviews done offline give the same result.

const INTERVAL_DAYS = [1, 2, 4, 7, 15, 30];
const MAX_BOX = INTERVAL_DAYS.length - 1;
const RESULTS = ['got', 'partly', 'missed'];
const DAY_MS = 24 * 60 * 60 * 1000;

function nextState(box, status, result) {
  if (result === 'missed') return { box: 0, status: 'active' };
  if (result === 'partly') return { box, status: status === 'mastered' ? 'mastered' : 'active' };
  // got
  if (box >= MAX_BOX) return { box: MAX_BOX, status: 'mastered' };
  return { box: box + 1, status: 'active' };
}

function nextReviewAt(from, box) {
  return new Date(new Date(from).getTime() + INTERVAL_DAYS[box] * DAY_MS);
}

module.exports = { INTERVAL_DAYS, MAX_BOX, RESULTS, nextState, nextReviewAt };
