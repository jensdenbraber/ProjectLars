// Holds pi/'s Zigbee2MQTT files to the contract, and runs the guard that
// refuses to start it on a missing or default network value.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdtempSync, readFileSync, writeFileSync, existsSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { messages, root } from '../lib/contract.js'

const dir = join(root, '..', 'pi', 'files', 'zigbee2mqtt')
const pushed = readFileSync(join(dir, 'configuration.yaml'), 'utf8')
const baseTopic = pushed.match(/^ {2}base_topic:\s*(\S+)\s*$/m)?.[1]

test('the pushed configuration names a base topic and the local-only listener', () => {
  assert.ok(baseTopic, 'mqtt.base_topic')
  assert.match(pushed, /^ {2}server:\s*mqtt:\/\/127\.0\.0\.1:1884\s*$/m)
})

test('every message Zigbee2MQTT publishes is under its base topic', () => {
  const z2m = messages.filter(([, m]) => m.publisher === 'Zigbee2MQTT')
  assert.ok(z2m.length > 0)
  for (const [name, m] of z2m) {
    // Exactly the base topic plus a device name or bridge/<topic>, so a base
    // topic cut down to a prefix of it (camper) does not pass.
    const rest = m.topic.startsWith(`${baseTopic}/`) ? m.topic.slice(baseTopic.length + 1) : null
    assert.ok(rest !== null && /^(bridge\/)?[^/]+$/.test(rest), `${name}: ${m.topic} is not directly under ${baseTopic}/`)
  }
})

test('the pushed configuration holds no network value', () => {
  assert.doesNotMatch(pushed, /^\s*(network_key|pan_id|ext_pan_id):/m)
})

// The guard, run on a copy of the files in a temporary folder.
const bash = spawnSync('bash', ['-c', 'true']).status === 0
const goodKey = '[9,8,7,6,5,4,3,2,1,0,9,8,7,6,5,4]'
const goodExt = '[1,2,3,4,5,6,7,8]'

function guard(values) {
  const tmp = mkdtempSync(join(tmpdir(), 'lars-z2m-'))
  try {
    const net = Object.entries(values).map(([k, v]) => `${k}=${v}`).join('\n') + '\n'
    writeFileSync(join(tmp, 'network.env'), net)
    const run = spawnSync('bash', [join(dir, 'prestart.sh')], {
      encoding: 'utf8',
      env: {
        ...process.env,
        LARS_ZIGBEE_NETWORK_FILE: join(tmp, 'network.env'),
        LARS_ZIGBEE_DATA: tmp,
        LARS_ZIGBEE_OWNER: process.env.USER ?? process.env.USERNAME ?? 'root',
      },
    })
    const out = join(tmp, 'configuration.yaml')
    return { ...run, merged: existsSync(out) ? readFileSync(out, 'utf8') : null }
  } finally {
    rmSync(tmp, { recursive: true, force: true })
  }
}
const good = { ZIGBEE_NETWORK_KEY: goodKey, ZIGBEE_PAN_ID: '1234', ZIGBEE_EXT_PAN_ID: goodExt }

test('the guard merges non-default values under advanced:', { skip: !bash }, () => {
  const r = guard(good)
  assert.equal(r.status, 0, r.stderr)
  const advanced = ['advanced:', `  network_key: ${goodKey}`, '  pan_id: 1234', `  ext_pan_id: ${goodExt}`]
  assert.ok(r.merged.includes(advanced.join('\n') + '\n'), r.merged)
  assert.ok(r.merged.includes('version: 5\n'))
})

const refusals = [
  ['ZIGBEE_NETWORK_KEY', 'REPLACE_ME', /ZIGBEE_NETWORK_KEY is REPLACE_ME/],
  ['ZIGBEE_NETWORK_KEY', 'GENERATE', /ZIGBEE_NETWORK_KEY is GENERATE/],
  ['ZIGBEE_NETWORK_KEY', '[1, 3, 5, 7, 9, 11, 13, 15, 0, 2, 4, 6, 8, 10, 12, 13]', /ZIGBEE_NETWORK_KEY is Zigbee2MQTT's documented default/],
  ['ZIGBEE_NETWORK_KEY', '', /ZIGBEE_NETWORK_KEY is missing/],
  ['ZIGBEE_PAN_ID', 'REPLACE_ME', /ZIGBEE_PAN_ID is REPLACE_ME/],
  ['ZIGBEE_PAN_ID', '6754', /ZIGBEE_PAN_ID is Zigbee2MQTT's documented default/],
  ['ZIGBEE_PAN_ID', 'GENERATE', /ZIGBEE_PAN_ID is GENERATE/],
  ['ZIGBEE_EXT_PAN_ID', '[221,221,221,221,221,221,221,221]', /ZIGBEE_EXT_PAN_ID is Zigbee2MQTT's documented default/],
  ['ZIGBEE_EXT_PAN_ID', 'REPLACE_ME', /ZIGBEE_EXT_PAN_ID is REPLACE_ME/],
]
for (const [name, value, message] of refusals) {
  test(`the guard refuses ${name}=${value || '(empty)'}`, { skip: !bash }, () => {
    const r = guard({ ...good, [name]: value })
    assert.equal(r.status, 1)
    assert.match(r.stderr, message)
    assert.equal(r.merged, null, 'nothing written')
  })
}

test('the guard refuses a missing value', { skip: !bash }, () => {
  const { ZIGBEE_EXT_PAN_ID, ...rest } = good
  const r = guard(rest)
  assert.equal(r.status, 1)
  assert.match(r.stderr, /ZIGBEE_EXT_PAN_ID is missing/)
})
