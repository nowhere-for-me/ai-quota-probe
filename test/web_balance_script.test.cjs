// node --test test/web_balance_script.test.cjs — entirely mocked, no network.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const AsyncFunction = Object.getPrototypeOf(async () => {}).constructor;
const body = readFileSync(join(__dirname, '../assets/web_balance.js'), 'utf8');
const read = new AsyncFunction('origin', 'path', 'fields', 'location', 'fetch', body);
const origin = 'https://fixture.example';
const path = '/api/user/self';
const fields = ['data.quota', 'data.used_quota'];

test('session fetch is same-origin, rejects redirects, and returns only numbers', async () => {
  let calls = 0;
  const output = await read(origin, path, fields, { origin }, async (url, options) => {
    calls++;
    assert.equal(url, origin + path);
    assert.equal(options.redirect, 'error');
    assert.equal(options.credentials, 'same-origin');
    assert.equal(options.mode, 'same-origin');
    return { ok: true, status: 200, json: async () => ({ data: {
      quota: '12.5', used_quota: 'fixture-private', email: 'fixture-private',
    } }) };
  });
  assert.equal(calls, 1);
  assert.deepEqual(JSON.parse(output), { status: 200, values: { 'data.quota': 12.5 } });
});

test('a foreign page or endpoint makes zero requests', async () => {
  let calls = 0;
  const mockFetch = () => { calls++; };
  assert.equal(await read(origin, path, fields, { origin: 'https://other.example' }, mockFetch), null);
  assert.equal(await read(origin, '//other.example/path', fields, { origin }, mockFetch), null);
  assert.equal(calls, 0);
});

test('no response body or exception text returned on failure', async () => {
  let parsed = false;
  const result = await read(origin, path, fields, { origin }, async () => ({
    ok: false, status: 403, json() { parsed = true; throw Error('fixture-private'); },
  }));
  assert.deepEqual(JSON.parse(result), { status: 403, values: {} });
  assert.equal(parsed, false);
  assert.equal(await read(origin, path, fields, { origin }, async () => { throw Error('fixture-private'); }), null);
});
