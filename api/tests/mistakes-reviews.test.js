const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { DAY, startServer, stopServer, api, registerUser, isNear } = require('./helpers');

describe('Mistakes and reviews', () => {
  const physics = randomUUID();
  const chemistry = randomUUID();
  const kinematics = randomUUID();
  const organic = randomUUID();
  const m1 = randomUUID();
  const m2 = randomUUID();
  const m3 = randomUUID();
  const content = {
    question: 'A car accelerates from rest at 2 m/s^2 for 5 s. Distance?',
    myAnswer: '10 m',
    correctAnswer: '25 m (s = 1/2 a t^2)',
  };
  let userA;
  let userB;

  const m1Body = (version, extra = {}) => ({
    version,
    subjectId: physics,
    topicId: kinematics,
    title: 'Forgot the 1/2 in s = ut + 1/2at^2',
    mistakeType: 'formula',
    ...content,
    ...extra,
  });

  before(async () => {
    await startServer();
    userA = await registerUser('Alice');
    userB = await registerUser('Bob');
    await api('POST', '/subjects', { id: physics, name: 'Physics' }, userA);
    await api('POST', '/subjects', { id: chemistry, name: 'Chemistry' }, userA);
    await api('POST', '/topics', { id: kinematics, subjectId: physics, name: 'Kinematics' }, userA);
    await api('POST', '/topics', { id: organic, subjectId: chemistry, name: 'Organic' }, userA);
  });
  after(stopServer);

  describe('Creating', () => {
    it('creates a mistake with a client UUID and an initial schedule', async () => {
      const { version, ...body } = m1Body(1, { id: m1 });
      const res = await api('POST', '/mistakes', body, userA);
      assert.equal(res.status, 201);
      assert.equal(res.body.data.box, 0);
      assert.equal(res.body.data.status, 'active');
      assert.equal(res.body.data.version, 1);
      assert.equal(res.body.data.reviewCount, 0);
      assert.ok(isNear(res.body.data.nextReviewAt, DAY));
    });

    it('returns the existing mistake when the same create is retried', async () => {
      const res = await api('POST', '/mistakes', { id: m1, subjectId: physics, title: 'Retry', mistakeType: 'formula', ...content }, userA);
      assert.equal(res.status, 200);
      assert.match(res.body.data.title, /^Forgot/);
    });

    it('returns one validation error per invalid field', async () => {
      const res = await api('POST', '/mistakes', { subjectId: physics, title: 'ab', correctAnswer: 'x', mistakeType: 'lazy', severity: 5 }, userA);
      assert.equal(res.status, 400);
      const fields = res.body.error.details.map((d) => d.field);
      assert.deepEqual([...fields].sort(), ['mistakeType', 'question', 'severity', 'title']);
    });

    it('rejects a topic from a different subject', async () => {
      const res = await api('POST', '/mistakes', { subjectId: chemistry, topicId: kinematics, title: 'Wrong topic', mistakeType: 'other', ...content }, userA);
      assert.equal(res.status, 400);
      assert.equal(res.body.error.details[0].field, 'topicId');
    });

    it('rejects an unknown subject', async () => {
      const res = await api('POST', '/mistakes', { subjectId: randomUUID(), title: 'No subject', mistakeType: 'other', ...content }, userA);
      assert.equal(res.status, 400);
    });

    it('creates mistakes without a topic and with a source', async () => {
      const a = await api('POST', '/mistakes', { id: m2, subjectId: physics, title: 'Sign error in projectile question', mistakeType: 'careless', severity: 3, ...content }, userA);
      assert.equal(a.status, 201);
      assert.equal(a.body.data.topicId, null);
      const b = await api('POST', '/mistakes', { id: m3, subjectId: chemistry, topicId: organic, title: 'Mixed up SN1 and SN2', mistakeType: 'concept', source: '2023 Paper Q12', ...content }, userA);
      assert.equal(b.status, 201);
    });
  });

  describe('Listing, filtering and searching', () => {
    const idsOf = (res) => res.body.data.map((m) => m.id);

    it('lists newest first', async () => {
      assert.deepEqual(idsOf(await api('GET', '/mistakes', null, userA)), [m3, m2, m1]);
    });

    it('filters by subject, topic and type', async () => {
      assert.equal((await api('GET', `/mistakes?subjectId=${physics}`, null, userA)).body.data.length, 2);
      assert.deepEqual(idsOf(await api('GET', `/mistakes?topicId=${kinematics}`, null, userA)), [m1]);
      assert.deepEqual(idsOf(await api('GET', '/mistakes?type=careless', null, userA)), [m2]);
    });

    it('searches case-insensitively, including the source', async () => {
      assert.deepEqual(idsOf(await api('GET', '/mistakes?q=paper%20q12', null, userA)), [m3]);
    });

    it('treats regex characters in the search as plain text', async () => {
      const res = await api('GET', `/mistakes?q=${encodeURIComponent('a+b([')}`, null, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.length, 0);
    });

    it('sorts by severity', async () => {
      assert.equal(idsOf(await api('GET', '/mistakes?sort=severity', null, userA))[0], m2);
    });

    it('returns nothing due before any review is due', async () => {
      assert.equal((await api('GET', '/mistakes?due=true', null, userA)).body.data.length, 0);
    });

    it('rejects invalid filter values', async () => {
      const res = await api('GET', '/mistakes?type=lazy&sort=random', null, userA);
      assert.equal(res.status, 400);
      assert.equal(res.body.error.details.length, 2);
    });
  });

  describe('User isolation', () => {
    it("hides another user's mistakes", async () => {
      assert.equal((await api('GET', '/mistakes', null, userB)).body.data.length, 0);
      assert.equal((await api('GET', `/mistakes/${m1}`, null, userB)).status, 404);
    });

    it("does not let another user review the mistake", async () => {
      assert.equal((await api('POST', `/mistakes/${m1}/reviews`, { result: 'got' }, userB)).status, 404);
    });

    it("does not let another user create a mistake in the subject", async () => {
      const res = await api('POST', '/mistakes', { subjectId: physics, title: 'Sneaky one', mistakeType: 'other', ...content }, userB);
      assert.equal(res.status, 400);
    });
  });

  describe('Updating', () => {
    it('updates with the correct version', async () => {
      const res = await api('PUT', `/mistakes/${m1}`, m1Body(1, { fixNote: 'Write the formula first' }), userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.version, 2);
      assert.equal(res.body.data.fixNote, 'Write the formula first');
    });

    it('returns 409 for a stale version', async () => {
      const res = await api('PUT', `/mistakes/${m1}`, m1Body(1, { title: 'Old edit' }), userA);
      assert.equal(res.status, 409);
      assert.equal(res.body.error.details.server.version, 2);
    });

    it('ignores schedule fields sent in an update', async () => {
      const res = await api('PUT', `/mistakes/${m1}`, m1Body(2, { box: 5 }), userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.box, 0);
      assert.equal(res.body.data.version, 3);
    });
  });

  describe('Reviews', () => {
    const reviewId = randomUUID();
    let latestReviewId;

    it('moves the mistake from box 0 to 1 on "got"', async () => {
      const res = await api('POST', `/mistakes/${m1}/reviews`, { id: reviewId, result: 'got' }, userA);
      assert.equal(res.status, 201);
      assert.equal(res.body.data.review.boxBefore, 0);
      assert.equal(res.body.data.review.boxAfter, 1);
      assert.equal(res.body.data.mistake.box, 1);
      assert.equal(res.body.data.mistake.reviewCount, 1);
      assert.ok(isNear(res.body.data.mistake.nextReviewAt, 2 * DAY));
    });

    it('does not change the mistake version', async () => {
      assert.equal((await api('GET', `/mistakes/${m1}`, null, userA)).body.data.version, 3);
    });

    it('returns the existing review when the same review is retried', async () => {
      const res = await api('POST', `/mistakes/${m1}/reviews`, { id: reviewId, result: 'got' }, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.mistake.reviewCount, 1);
    });

    it('follows the Leitner rules for got, partly and missed', async () => {
      const got = await api('POST', `/mistakes/${m1}/reviews`, { result: 'got' }, userA);
      assert.equal(got.body.data.mistake.box, 2);
      assert.ok(isNear(got.body.data.mistake.nextReviewAt, 4 * DAY));
      const partly = await api('POST', `/mistakes/${m1}/reviews`, { result: 'partly' }, userA);
      assert.equal(partly.body.data.mistake.box, 2);
      const missed = await api('POST', `/mistakes/${m1}/reviews`, { result: 'missed' }, userA);
      assert.equal(missed.body.data.mistake.box, 0);
      assert.equal(missed.body.data.mistake.reviewCount, 4);
      latestReviewId = missed.body.data.review.id;
    });

    it('lists the review history newest first', async () => {
      const res = await api('GET', `/mistakes/${m1}/reviews`, null, userA);
      assert.equal(res.body.data.length, 4);
      assert.equal(res.body.data[0].result, 'missed');
    });

    it('rejects an invalid result', async () => {
      assert.equal((await api('POST', `/mistakes/${m1}/reviews`, { result: 'maybe' }, userA)).status, 400);
    });

    it('rejects a review time in the future', async () => {
      const reviewedAt = new Date(Date.now() + DAY).toISOString();
      assert.equal((await api('POST', `/mistakes/${m1}/reviews`, { result: 'got', reviewedAt }, userA)).status, 400);
    });

    it('only allows undoing the latest review', async () => {
      const res = await api('DELETE', `/reviews/${reviewId}`, null, userA);
      assert.equal(res.status, 409);
    });

    it('restores the previous schedule on undo', async () => {
      const res = await api('DELETE', `/reviews/${latestReviewId}`, null, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.mistake.box, 2);
      assert.equal(res.body.data.mistake.reviewCount, 3);
      assert.equal(res.body.data.review.isDeleted, true);
    });

    it('treats a repeated undo as success', async () => {
      assert.equal((await api('DELETE', `/reviews/${latestReviewId}`, null, userA)).status, 200);
    });

    it('allows editing after reviews without a conflict', async () => {
      const res = await api('PUT', `/mistakes/${m1}`, m1Body(3, { title: 'Edited after reviewing' }), userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.version, 4);
      assert.equal(res.body.data.box, 2);
    });
  });

  describe('Mastery', () => {
    it('marks a mistake as mastered after six correct reviews', async () => {
      let res;
      for (let i = 0; i < 6; i += 1) {
        res = await api('POST', `/mistakes/${m2}/reviews`, { result: 'got' }, userA);
      }
      assert.equal(res.status, 201);
      assert.equal(res.body.data.mistake.box, 5);
      assert.equal(res.body.data.mistake.status, 'mastered');
    });

    it('filters mastered mistakes', async () => {
      const res = await api('GET', '/mistakes?status=mastered', null, userA);
      assert.deepEqual(res.body.data.map((m) => m.id), [m2]);
    });

    it('makes a reactivated mistake due immediately', async () => {
      const res = await api('PUT', `/mistakes/${m2}`, {
        version: 1, subjectId: physics, title: 'Sign error in projectile question', mistakeType: 'careless', severity: 3, status: 'active', ...content,
      }, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.status, 'active');
      assert.ok(new Date(res.body.data.nextReviewAt) <= new Date());
    });
  });

  describe('Due list and offline review times', () => {
    it('schedules a back-dated review from its review time', async () => {
      const reviewedAt = new Date(Date.now() - 3 * DAY).toISOString();
      const res = await api('POST', `/mistakes/${m3}/reviews`, { result: 'partly', reviewedAt }, userA);
      assert.equal(res.status, 201);
      assert.ok(isNear(res.body.data.mistake.nextReviewAt, -2 * DAY));
    });

    it('lists due mistakes', async () => {
      const res = await api('GET', '/mistakes?due=true&sort=nextReview', null, userA);
      assert.deepEqual(res.body.data.map((m) => m.id).sort(), [m2, m3].sort());
    });
  });

  describe('Concurrent reviews', () => {
    it('keeps the box and history consistent', async () => {
      const results = await Promise.all(
        Array.from({ length: 5 }, () => api('POST', `/mistakes/${m3}/reviews`, { result: 'got' }, userA)),
      );
      const succeeded = results.filter((r) => r.status === 201).length;
      const mistake = (await api('GET', `/mistakes/${m3}`, null, userA)).body.data;
      const history = (await api('GET', `/mistakes/${m3}/reviews`, null, userA)).body.data;
      assert.equal(mistake.reviewCount, 1 + succeeded);
      assert.equal(mistake.box, succeeded);
      assert.equal(history.length, 1 + succeeded);
    });
  });

  describe('Deleting', () => {
    it('keeps mistakes but clears the topic when a topic is deleted', async () => {
      assert.equal((await api('DELETE', `/topics/${kinematics}`, null, userA)).status, 200);
      assert.equal((await api('GET', `/mistakes/${m1}`, null, userA)).body.data.topicId, null);
    });

    it('rejects a mistake delete with a stale version', async () => {
      assert.equal((await api('DELETE', `/mistakes/${m1}?version=1`, null, userA)).status, 409);
    });

    it('deletes a mistake and its reviews', async () => {
      const res = await api('DELETE', `/mistakes/${m1}?version=4`, null, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.isDeleted, true);
      assert.equal((await api('GET', `/mistakes/${m1}/reviews`, null, userA)).status, 404);
    });

    it('deletes mistakes when their subject is deleted', async () => {
      assert.equal((await api('DELETE', `/subjects/${chemistry}`, null, userA)).status, 200);
      const res = await api('GET', '/mistakes', null, userA);
      assert.deepEqual(res.body.data.map((m) => m.id), [m2]);
    });
  });
});
