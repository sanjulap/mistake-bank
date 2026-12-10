const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { startServer, stopServer, api } = require('./helpers');

describe('Auth', () => {
  const email = 'student@example.com';
  let token;

  before(startServer);
  after(stopServer);

  it('registers a new user', async () => {
    const res = await api('POST', '/auth/register', { name: 'Test Student', email, password: 'secret123' });
    assert.equal(res.status, 201);
    assert.ok(res.body.token);
    assert.equal(res.body.user.email, email);
    assert.equal(res.body.user.passwordHash, undefined);
  });

  it('rejects a duplicate email regardless of case', async () => {
    const res = await api('POST', '/auth/register', { name: 'Test Student', email: email.toUpperCase(), password: 'secret123' });
    assert.equal(res.status, 409);
    assert.equal(res.body.error.code, 'CONFLICT');
  });

  it('rejects invalid registration fields', async () => {
    const res = await api('POST', '/auth/register', { name: 'T', email: 'bad', password: 'short' });
    assert.equal(res.status, 400);
    assert.deepEqual(res.body.error.details.map((d) => d.field).sort(), ['email', 'name', 'password']);
  });

  it('rejects a malformed JSON body', async () => {
    const res = await api('POST', '/auth/register', '{bad json');
    assert.equal(res.status, 400);
    assert.equal(res.body.error.code, 'INVALID_JSON');
  });

  it('logs in with correct credentials', async () => {
    const res = await api('POST', '/auth/login', { email, password: 'secret123' });
    assert.equal(res.status, 200);
    assert.ok(res.body.token);
    token = res.body.token;
  });

  it('rejects a wrong password', async () => {
    const res = await api('POST', '/auth/login', { email, password: 'wrong' });
    assert.equal(res.status, 401);
    assert.equal(res.body.error.message, 'Invalid email or password');
  });

  it('gives the same error for an unknown email', async () => {
    const res = await api('POST', '/auth/login', { email: 'nobody@example.com', password: 'secret123' });
    assert.equal(res.status, 401);
    assert.equal(res.body.error.message, 'Invalid email or password');
  });

  it('returns the current user with a valid token', async () => {
    const res = await api('GET', '/auth/me', null, token);
    assert.equal(res.status, 200);
    assert.equal(res.body.user.email, email);
  });

  it('rejects requests without a token', async () => {
    const res = await api('GET', '/auth/me');
    assert.equal(res.status, 401);
  });

  it('rejects an invalid token', async () => {
    const res = await api('GET', '/auth/me', null, 'abc.def.ghi');
    assert.equal(res.status, 401);
    assert.equal(res.body.error.message, 'Invalid token');
  });
});
