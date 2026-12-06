// Every fixture in fixtures/<message>/ passes its message's schema, and every
// one in fixtures/<message>/invalid/ is dropped.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { checkPayload } from '../payload.js';
import contract from '../contract.json' with { type: 'json' };

const fixturesDir = new URL('../fixtures/', import.meta.url);

// A fixture file is the payload itself, less the one newline a file ends with.
function readFixture(url) {
  return readFileSync(url, 'utf8').replace(/\n$/, '');
}

function filesIn(url) {
  if (!existsSync(url)) return [];
  return readdirSync(url).filter((name) => statSync(new URL(name, url)).isFile());
}

for (const name of Object.keys(contract.messages)) {
  const dir = new URL(`${name}/`, fixturesDir);
  const valid = filesIn(dir);
  const invalid = filesIn(new URL('invalid/', dir));

  test(`${name} has at least one valid fixture`, () => {
    assert.ok(valid.length > 0, `add a payload to fixtures/${name}/`);
  });

  for (const file of valid) {
    test(`${name}: ${file} passes`, () => {
      const { ok, errors } = checkPayload(name, readFixture(new URL(file, dir)));
      assert.ok(ok, `fixtures/${name}/${file} should pass: ${JSON.stringify(errors)}`);
    });
  }

  for (const file of invalid) {
    test(`${name}: invalid/${file} is dropped`, () => {
      const { ok } = checkPayload(name, readFixture(new URL(`invalid/${file}`, dir)));
      assert.equal(ok, false, `fixtures/${name}/invalid/${file} should be dropped, but passes`);
    });
  }
}

test('every fixtures folder belongs to a message in contract.json', () => {
  const folders = readdirSync(fixturesDir).filter((n) => statSync(new URL(n, fixturesDir)).isDirectory());
  const orphans = folders.filter((folder) => !(folder in contract.messages));
  assert.deepEqual(orphans, []);
});
