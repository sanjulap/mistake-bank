const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { startServer, stopServer, api, registerUser } = require('./helpers');

describe('Subjects and topics', () => {
  const subjectId = randomUUID();
  const topicId = randomUUID();
  let userA;
  let userB;

  before(async () => {
    await startServer();
    userA = await registerUser('Alice');
    userB = await registerUser('Bob');
  });
  after(stopServer);

  describe('Subjects', () => {
    it('creates a subject with a client UUID', async () => {
      const res = await api('POST', '/subjects', { id: subjectId, name: 'Physics', colorHex: '#E91E63', examDate: '2027-08-10' }, userA);
      assert.equal(res.status, 201);
      assert.equal(res.body.data.id, subjectId);
      assert.equal(res.body.data.version, 1);
      assert.equal('userId' in res.body.data, false);
    });

    it('returns the existing subject when the same create is retried', async () => {
      const res = await api('POST', '/subjects', { id: subjectId, name: 'Physics' }, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.id, subjectId);
    });

    it('rejects a duplicate name with different case', async () => {
      const res = await api('POST', '/subjects', { name: 'PHYSICS' }, userA);
      assert.equal(res.status, 409);
      assert.equal(res.body.error.code, 'DUPLICATE');
    });

    it('rejects an invalid name, colour and exam date', async () => {
      const res = await api('POST', '/subjects', { name: 'P', colorHex: 'red', examDate: 'soon' }, userA);
      assert.equal(res.status, 400);
      assert.deepEqual(res.body.error.details.map((d) => d.field).sort(), ['colorHex', 'examDate', 'name']);
    });

    it('generates a UUID and default colour when not provided', async () => {
      const res = await api('POST', '/subjects', { name: 'Chemistry' }, userA);
      assert.equal(res.status, 201);
      assert.match(res.body.data.id, /^[0-9a-f-]{36}$/);
      assert.equal(res.body.data.colorHex, '#3F51B5');
    });

    it('lists subjects sorted by name', async () => {
      const res = await api('GET', '/subjects', null, userA);
      assert.equal(res.status, 200);
      assert.deepEqual(res.body.data.map((s) => s.name), ['Chemistry', 'Physics']);
    });

    it('gets a subject by id', async () => {
      const res = await api('GET', `/subjects/${subjectId}`, null, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.name, 'Physics');
    });

    it('returns 404 for an unknown id', async () => {
      const res = await api('GET', `/subjects/${randomUUID()}`, null, userA);
      assert.equal(res.status, 404);
    });

    it('returns 400 for a malformed id', async () => {
      const res = await api('GET', '/subjects/abc', null, userA);
      assert.equal(res.status, 400);
    });

    it("hides another user's subject", async () => {
      assert.equal((await api('GET', `/subjects/${subjectId}`, null, userB)).status, 404);
      const list = await api('GET', '/subjects', null, userB);
      assert.equal(list.body.data.length, 0);
    });

    it('requires a token', async () => {
      assert.equal((await api('GET', '/subjects')).status, 401);
    });

    it('updates with the correct version', async () => {
      const res = await api('PUT', `/subjects/${subjectId}`, { version: 1, name: 'Physics (A/L)', colorHex: '#E91E63', examDate: null }, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.version, 2);
      assert.equal(res.body.data.examDate, null);
    });

    it('returns 409 with the server copy for a stale version', async () => {
      const res = await api('PUT', `/subjects/${subjectId}`, { version: 1, name: 'Old edit' }, userA);
      assert.equal(res.status, 409);
      assert.equal(res.body.error.code, 'CONFLICT');
      assert.equal(res.body.error.details.server.version, 2);
    });

    it('requires a version on update', async () => {
      const res = await api('PUT', `/subjects/${subjectId}`, { name: 'No version' }, userA);
      assert.equal(res.status, 400);
    });

    it('rejects renaming to a name already used', async () => {
      const res = await api('PUT', `/subjects/${subjectId}`, { version: 2, name: 'chemistry' }, userA);
      assert.equal(res.status, 409);
      assert.equal(res.body.error.code, 'DUPLICATE');
    });

    it("does not let another user update the subject", async () => {
      const res = await api('PUT', `/subjects/${subjectId}`, { version: 2, name: 'Hacked' }, userB);
      assert.equal(res.status, 404);
    });
  });

  describe('Topics', () => {
    it('creates a topic', async () => {
      const res = await api('POST', '/topics', { id: topicId, subjectId, name: 'Kinematics' }, userA);
      assert.equal(res.status, 201);
      assert.equal(res.body.data.subjectId, subjectId);
    });

    it('rejects an unknown subject', async () => {
      const res = await api('POST', '/topics', { subjectId: randomUUID(), name: 'Orphan' }, userA);
      assert.equal(res.status, 400);
      assert.equal(res.body.error.details[0].field, 'subjectId');
    });

    it("does not let another user add a topic to the subject", async () => {
      const res = await api('POST', '/topics', { subjectId, name: 'Intruder' }, userB);
      assert.equal(res.status, 400);
    });

    it('rejects a duplicate topic name in the same subject', async () => {
      const res = await api('POST', '/topics', { subjectId, name: 'kinematics' }, userA);
      assert.equal(res.status, 409);
    });

    it('lists topics of a subject sorted by name', async () => {
      await api('POST', '/topics', { subjectId, name: 'Dynamics' }, userA);
      const res = await api('GET', `/topics?subjectId=${subjectId}`, null, userA);
      assert.equal(res.status, 200);
      assert.deepEqual(res.body.data.map((t) => t.name), ['Dynamics', 'Kinematics']);
    });

    it('updates a topic', async () => {
      const res = await api('PUT', `/topics/${topicId}`, { version: 1, subjectId, name: 'Kinematics & Motion' }, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.version, 2);
    });
  });

  describe('Deleting', () => {
    it('rejects a delete with a stale version', async () => {
      const res = await api('DELETE', `/subjects/${subjectId}?version=1`, null, userA);
      assert.equal(res.status, 409);
    });

    it('soft-deletes with the correct version', async () => {
      const res = await api('DELETE', `/subjects/${subjectId}?version=2`, null, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.isDeleted, true);
      assert.equal(res.body.data.version, 3);
    });

    it('cascades the delete to topics', async () => {
      const res = await api('GET', `/topics?subjectId=${subjectId}`, null, userA);
      assert.equal(res.body.data.length, 0);
    });

    it('treats a repeated delete as success', async () => {
      const res = await api('DELETE', `/subjects/${subjectId}`, null, userA);
      assert.equal(res.status, 200);
      assert.equal(res.body.data.isDeleted, true);
    });

    it('returns 404 for a deleted subject', async () => {
      assert.equal((await api('GET', `/subjects/${subjectId}`, null, userA)).status, 404);
    });

    it('returns 409 when updating a deleted subject', async () => {
      const res = await api('PUT', `/subjects/${subjectId}`, { version: 3, name: 'Revive' }, userA);
      assert.equal(res.status, 409);
      assert.equal(res.body.error.details.server.isDeleted, true);
    });

    it('allows the name to be reused after delete', async () => {
      const res = await api('POST', '/subjects', { name: 'Physics' }, userA);
      assert.equal(res.status, 201);
    });
  });
});
