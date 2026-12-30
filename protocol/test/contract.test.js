import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, readdirSync, existsSync, statSync } from 'node:fs'
import { join, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'
import { contract, messages, validators, accepts } from '../lib/contract.js'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const fixturesDir = join(root, 'fixtures')

function files(dir) {
  return existsSync(dir)
    ? readdirSync(dir).filter((f) => statSync(join(dir, f)).isFile())
    : []
}

test('every message has what a reader needs', () => {
  const topics = new Set()
  for (const [name, m] of messages) {
    assert.match(name, /^[a-z0-9_]+$/, name)
    assert.equal(typeof m.description, 'string', `${name} description`)
    assert.match(m.topic, /^[A-Za-z0-9_/{}-]+$/, `${name} topic`)
    assert.ok(!topics.has(m.topic), `${name} shares its topic`)
    topics.add(m.topic)
    assert.equal(typeof m.publisher, 'string', `${name} publisher`)
    assert.ok(Array.isArray(m.subscribers), `${name} subscribers`)
    assert.equal(typeof m.retained, 'boolean', `${name} retained`)
    assert.ok([0, 1, 2].includes(m.qos), `${name} qos`)
    assert.equal(typeof m.network_writable, 'boolean', `${name} network_writable`)
    assert.ok(['json', 'text'].includes(m.payload.format), `${name} payload format`)
  }
})

test('every schema compiles', () => {
  assert.equal(validators.size, messages.length)
})

test('only the two Commands and the Fresh water Sensor\'s two messages are network-writable', () => {
  const writable = messages.filter(([, m]) => m.network_writable).map(([n]) => n).sort()
  assert.deepEqual(writable, [
    'boiler_command',
    'fresh_water_level',
    'fresh_water_sensor_connected',
    'waterpump_command',
  ])
})

test('every message Lars needs is there', () => {
  const topics = messages.map(([, m]) => m.topic).sort()
  assert.deepEqual(topics, [
    'camper/actuators/boiler/in',
    'camper/actuators/boiler/out',
    'camper/actuators/waterpump/in',
    'camper/actuators/waterpump/out',
    'camper/panel/backlight',
    'camper/pinservice/mapping',
    'camper/pinservice/mapping/boiler/set',
    'camper/pinservice/mapping/waterpump/set',
    'camper/pinservice/state',
    'camper/sensors/binnen',
    'camper/sensors/bridge/info',
    'camper/sensors/bridge/state',
    'camper/sensors/buiten',
    'camper/sensors/koelkast',
    'camper/sensors/vriezer',
    'camper/sensors/watertanklevels',
    'camper/sensors/watertanklevels/{mac}/out',
  ])
})

test('only pin_service_state has a last will, and it is the offline payload', () => {
  const withWill = messages.filter(([, m]) => 'last_will' in m)
  assert.deepEqual(withWill.map(([n]) => n), ['pin_service_state'])
  const will = withWill[0][1].last_will
  assert.equal(will.retained, true)
  assert.equal(will.qos, 0)
  assert.equal(will.payload.state, 'offline')
  assert.ok(validators.get('pin_service_state')(will.payload), 'the will passes its own schema')
})

test('every fixtures folder belongs to a message', () => {
  for (const dir of readdirSync(fixturesDir)) {
    assert.ok(contract.messages[dir], `fixtures/${dir} has no message`)
  }
})

for (const [name] of messages) {
  const dir = join(fixturesDir, name)
  const valid = files(dir)
  const invalid = files(join(dir, 'invalid'))

  test(`${name}: has a valid and an invalid fixture`, () => {
    assert.ok(valid.length > 0, 'no valid fixture')
    assert.ok(invalid.length > 0, 'no invalid fixture')
  })

  for (const file of valid) {
    test(`${name}: ${file} passes`, () => {
      assert.ok(accepts(name, readFileSync(join(dir, file), 'utf8')))
    })
  }
  for (const file of invalid) {
    test(`${name}: invalid/${file} fails`, () => {
      assert.ok(!accepts(name, readFileSync(join(dir, 'invalid', file), 'utf8')))
    })
  }
}
