import { test } from 'node:test'
import assert from 'node:assert/strict'
import { messages, topicFilter } from '../lib/contract.js'
import { readAcl, readConfig } from '../lib/broker.js'

test('the network ACL writes exactly the contract\'s network-writable messages', () => {
  const writable = messages
    .filter(([, m]) => m.network_writable)
    .map(([, m]) => topicFilter(m.topic))
    .sort()
  assert.deepEqual([...readAcl().write].sort(), writable)
})

test('a Wi-Fi client reads everything', () => {
  assert.deepEqual(readAcl().read, ['#'])
})

test('mosquitto.conf has per_listener_settings before any security option', () => {
  const { global, listeners } = readConfig()
  assert.deepEqual(
    global.find(([k]) => k === 'per_listener_settings'),
    ['per_listener_settings', 'true'],
  )
  assert.ok(!global.some(([k]) => k === 'allow_anonymous' || k === 'acl_file'))
  assert.ok(listeners.length > 0)
})

test('mosquitto.conf has the four listeners, each anonymous', () => {
  const { listeners } = readConfig()
  const shape = listeners.map((l) => ({
    port: l.port,
    bind: l.bind,
    protocol: l.options.get('protocol') ?? 'mqtt',
    anonymous: l.options.get('allow_anonymous'),
    acl: l.options.has('acl_file'),
  }))
  assert.deepEqual(shape, [
    { port: 1883, bind: null, protocol: 'mqtt', anonymous: 'true', acl: true },
    { port: 9001, bind: '127.0.0.1', protocol: 'websockets', anonymous: 'true', acl: true },
    { port: 1884, bind: '127.0.0.1', protocol: 'mqtt', anonymous: 'true', acl: false },
    { port: 9002, bind: '127.0.0.1', protocol: 'websockets', anonymous: 'true', acl: false },
  ])
})

test('mosquitto.conf has Debian\'s persistence and logs to stdout', () => {
  const { global } = readConfig()
  const has = (k, v) => assert.ok(global.some(([a, b]) => a === k && b === v), `${k} ${v}`)
  has('persistence', 'true')
  has('persistence_location', '/var/lib/mosquitto/')
  has('autosave_interval', '1800')
  has('log_dest', 'stdout')
  has('log_timestamp', 'false')
})
