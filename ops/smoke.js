import assert from 'node:assert/strict';
const base = process.argv[2] || 'http://127.0.0.1:3000';
const expected = process.argv[3] || 'local';
const environment = process.argv[4];
for (const path of ['/health', '/api/hello']) {
  const response = await fetch(new URL(path, base), { signal: AbortSignal.timeout(5000) });
  assert.equal(response.status, 200, 'Unexpected status for ' + path);
  const body = await response.json();
  assert.equal(body.revision, expected, 'Wrong revision for ' + path);
  if (path === '/health') assert.equal(body.status, 'ok');
  else {
    assert.ok(body.message && body.environment);
    if (environment) assert.equal(body.environment, environment, 'Wrong environment');
  }
  console.log('PASS', path, response.status, JSON.stringify(body));
}
