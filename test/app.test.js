import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createApp } from '../src/app.js';

let server;
let url;

before(async () => {
  server = createApp({ APP_ENV: 'test', APP_REVISION: 'v1' }).listen(0, '127.0.0.1');
  await once(server, 'listening');
  url = `http://127.0.0.1:${server.address().port}`;
});

after(() => new Promise((resolve) => server.close(resolve)));

test('GET /health returns ok status', async () => {
  const res = await fetch(`${url}/health`);
  assert.equal(res.status, 200);
  const data = await res.json();
  assert.equal(data.status, 'ok');
  assert.equal(data.revision, 'v1');
});

test('GET /api/hello returns greeting JSON', async () => {
  const res = await fetch(`${url}/api/hello`);
  assert.equal(res.status, 200);
  const data = await res.json();
  assert.equal(data.message, 'Hello from Shipcheck!');
  assert.equal(data.environment, 'test');
  assert.equal(data.revision, 'v1');
});

test('GET / serves the HTML page', async () => {
  const res = await fetch(url);
  assert.equal(res.status, 200);
  const html = await res.text();
  assert.match(html, /Shipcheck/);
});

test('unknown route returns 404 JSON', async () => {
  const res = await fetch(`${url}/missing`);
  assert.equal(res.status, 404);
  assert.deepEqual(await res.json(), { error: 'Not found' });
});

test('dashboard and deployment endpoints cannot serve a cached revision', async () => {
  for (const path of ['/', '/health', '/api/hello']) {
    const res = await fetch(url + path);
    assert.equal(res.headers.get('cache-control'), 'no-store');
    assert.equal(res.headers.get('x-powered-by'), null);
    await res.text();
  }
});

test('repository and deployment files stay outside the web root', async () => {
  for (const path of ['/.env', '/.github/workflows/release.yml', '/ops/deploy.sh', '/package-lock.json']) {
    const res = await fetch(url + path);
    assert.equal(res.status, 404);
    await res.text();
  }
});

test('an invalid server port fails before listening', async () => {
  const { spawnSync } = await import('node:child_process');
  const result = spawnSync(process.execPath, ['src/server.js'], {
    env: { ...process.env, PORT: '70000' }, encoding: 'utf8', timeout: 4000
  });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /PORT must be an integer/);
});
