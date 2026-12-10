process.env.NODE_ENV = 'test';
process.env.MONGODB_URI =process.env.MONGODB_TEST_URI || 'mongodb://127.0.0.1:27017/mistake_bank_test';
process.env.JWT_SECRET = process.env.JWT_SECRET || 'test-secret';
process.env.SYNC_OVERLAP_MS = '1500';

const mongoose = require('mongoose');
const app = require('../src/app');

const DAY = 24 * 60 * 60 * 1000;
let server;
let baseUrl;

async function resetDatabase() {
  await mongoose.connection.dropDatabase();
  await Promise.all(Object.values(mongoose.models).map((model) => model.createIndexes()));
}

async function startServer() {
  await mongoose.connect(process.env.MONGODB_URI);
  if (!mongoose.connection.name.endsWith('_test')) {
    throw new Error(`Refusing to run tests against database "${mongoose.connection.name}"`);
  }
  await resetDatabase();
  server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}/api/v1`;
}

async function stopServer() {
  await mongoose.connection.dropDatabase();
  await mongoose.disconnect();
  await new Promise((resolve) => server.close(resolve));
}

async function api(method, path, body, token) {
  const res = await fetch(baseUrl + path, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token && { Authorization: `Bearer ${token}` }),
    },
    body: body === undefined || body === null ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
  });
  return { status: res.status, body: await res.json() };
}

let userCounter = 0;
async function registerUser(name = 'Student') {
  userCounter += 1;
  const res = await api('POST', '/auth/register', {
    name,
    email: `student${userCounter}_${Date.now()}@example.com`,
    password: 'secret123',
  });
  return res.body.token;
}

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function isNear(iso, offsetMs, toleranceMs = 60 * 1000) {
  return Math.abs(new Date(iso).getTime() - (Date.now() + offsetMs)) < toleranceMs;
}

module.exports = { DAY, startServer, stopServer, api, registerUser, wait, isNear };
