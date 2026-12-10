const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { DAY, startServer, stopServer, api, registerUser, wait } = require('./helpers');

describe('Sync', () => {
  const deletedEarly = randomUUID();
  const physics = randomUUID();
  const chemistry = randomUUID();
  const biology = randomUUID();
  const maths = randomUUID();
  const kinematics = randomUUID();
  const mistake = randomUUID();
  let userA;
  let userB;
  let full;
  let delta;
  let reviewId;

  const ids = (list) => list.map((x) => x.id);
  const since = (time) => `/sync/changes?since=${encodeURIComponent(time)}`;

  before(async () => {
    await startServer();
    userA = await registerUser('Alice');
    userB = await registerUser('Bob');
    await api('POST', '/subjects', { id: deletedEarly, name: 'Deleted early' }, userA);
    await api('DELETE', `/subjects/${deletedEarly}`, null, userA);
    for (const [id, name] of [[physics, 'Physics'], [chemistry, 'Chemistry'], [biology, 'Biology'], [maths, 'Maths']]) {
      await api('POST', '/subjects', { id, name }, userA);
    }
    await api('POST', '/topics', { id: kinematics, subjectId: physics, name: 'Kinematics' }, userA);
    await api('POST', '/mistakes', {
      id: mistake, subjectId: physics, topicId: kinematics, title: 'Forgot the half', question: 'Q?', correctAnswer: 'A', mistakeType: 'concept',
    }, userA);
  });
  after(stopServer);

  describe('Full sync', () => {
    it('downloads all live records without a since time', async () => {
      const res = await api('GET', '/sync/changes', null, userA);
      assert.equal(res.status, 200);
      full = res.body.data;
      assert.equal(full.fullSync, true);
      assert.equal(full.subjects.length, 4);
      assert.equal(full.topics.length, 1);
      assert.equal(full.mistakes.length, 1);
      assert.equal(full.reviews.length, 0);
    });

    it('leaves out deleted records', () => {
      assert.equal(ids(full.subjects).includes(deletedEarly), false);
    });

    it('returns the server time', () => {
      assert.ok(!Number.isNaN(Date.parse(full.serverTime)));
    });

    it("does not include another user's records", async () => {
      const res = await api('GET', '/sync/changes', null, userB);
      assert.equal(res.body.data.subjects.length + res.body.data.topics.length + res.body.data.mistakes.length, 0);
    });
  });

  describe('Delta sync', () => {
    let lastPull;

    before(async () => {
      await wait(2000);
      await api('PUT', `/subjects/${biology}`, { version: 1, name: 'Biology (edited before pull)' }, userA);
      await wait(500);
      lastPull = (await api('GET', since(full.serverTime), null, userA)).body.data.serverTime;

      await api('PUT', `/subjects/${physics}`, { version: 1, name: 'Physics (A/L)' }, userA);
      await api('DELETE', `/topics/${kinematics}`, null, userA);
      reviewId = (await api('POST', `/mistakes/${mistake}/reviews`, { result: 'got' }, userA)).body.data.review.id;
      await api('DELETE', `/subjects/${chemistry}`, null, userA);

      const res = await api('GET', since(lastPull), null, userA);
      assert.equal(res.status, 200);
      delta = res.body.data;
    });

    it('marks the response as a delta', () => {
      assert.equal(delta.fullSync, false);
    });

    it('includes edited records', () => {
      assert.equal(delta.subjects.find((s) => s.id === physics).name, 'Physics (A/L)');
    });

    it('includes deleted records as tombstones', () => {
      assert.equal(delta.subjects.find((s) => s.id === chemistry).isDeleted, true);
      assert.equal(delta.topics.find((t) => t.id === kinematics).isDeleted, true);
    });

    it('includes changes made by cascades and reviews', () => {
      const m = delta.mistakes.find((x) => x.id === mistake);
      assert.equal(m.box, 1);
      assert.equal(m.topicId, null);
      assert.ok(ids(delta.reviews).includes(reviewId));
    });

    it('re-sends records changed just before the last pull', () => {
      assert.ok(ids(delta.subjects).includes(biology));
    });

    it('leaves out older unchanged records', () => {
      assert.equal(ids(delta.subjects).includes(maths), false);
      assert.equal(ids(delta.subjects).includes(deletedEarly), false);
    });

    it("does not include another user's changes", async () => {
      const res = await api('GET', since(lastPull), null, userB);
      const d = res.body.data;
      assert.equal(d.subjects.length + d.topics.length + d.mistakes.length + d.reviews.length, 0);
    });
  });

  describe('Validation', () => {
    it('rejects an invalid since time', async () => {
      assert.equal((await api('GET', '/sync/changes?since=yesterday', null, userA)).status, 400);
    });

    it('rejects a since time in the future', async () => {
      const future = new Date(Date.now() + DAY).toISOString();
      assert.equal((await api('GET', since(future), null, userA)).status, 400);
    });

    it('requires a token', async () => {
      assert.equal((await api('GET', '/sync/changes')).status, 401);
    });
  });
});
