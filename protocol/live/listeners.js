// The live check of the broker's listeners. Run against a Mosquitto that runs
// pi/'s real config and ACL (protocol.yml's `broker` job does this):
//
//   npm run test:live
//
// For every message in contract.json it publishes an example on each of the
// four listeners, and checks, on a subscriber on the full-access listener
// 1884, that it arrives exactly when the listener is local-only or the message
// is network-writable. Mosquitto drops a refused publish silently, so a
// message expected not to arrive is waited for a short time.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join } from 'node:path'
import mqtt from 'mqtt'
import { root, messages, sampleTopic } from '../lib/contract.js'

const host = process.env.MQTT_HOST ?? '127.0.0.1'
const listeners = [
  { name: '1883', url: `mqtt://${host}:1883`, localOnly: false },
  { name: 'WebSocket 9001', url: `ws://${host}:9001`, localOnly: false },
  { name: '1884', url: `mqtt://${host}:1884`, localOnly: true },
  { name: 'WebSocket 9002', url: `ws://${host}:9002`, localOnly: true },
]
const refusedWaitMs = 500
const arrivalTimeoutMs = 5000

function example(name) {
  const dir = join(root, 'fixtures', name)
  const file = readdirSync(dir)
    .filter((f) => statSync(join(dir, f)).isFile())
    .sort()[0]
  assert.ok(file, `${name} has no valid fixture`)
  return readFileSync(join(dir, file))
}

// The broker may still be starting: retry the first connection.
async function connect(url) {
  for (let attempt = 0; ; attempt++) {
    try {
      return await mqtt.connectAsync(url, { reconnectPeriod: 0, connectTimeout: 2000 })
    } catch (err) {
      if (attempt >= 30) throw err
      await new Promise((r) => setTimeout(r, 1000))
    }
  }
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

test('every message reaches the broker exactly where its listener allows', async () => {
  const subscriber = await connect(`mqtt://${host}:1884`)
  const arrived = new Set()
  subscriber.on('message', (topic) => arrived.add(topic))
  await subscriber.subscribeAsync('#')
  const publishers = await Promise.all(listeners.map((l) => connect(l.url)))

  try {
    const failures = []
    for (const [name, m] of messages) {
      const topic = sampleTopic(m.topic)
      const payload = example(name)
      for (const [i, listener] of listeners.entries()) {
        const expected = listener.localOnly || m.network_writable
        arrived.delete(topic)
        await publishers[i].publishAsync(topic, payload, { qos: 1 })
        const deadline = Date.now() + (expected ? arrivalTimeoutMs : refusedWaitMs)
        while (!arrived.has(topic) && Date.now() < deadline) await sleep(20)
        if (arrived.has(topic) !== expected) {
          failures.push(
            `${name} on ${listener.name}: ${expected ? 'did not arrive' : 'arrived'}, expected the opposite`,
          )
        }
      }
    }
    assert.deepEqual(failures, [])
  } finally {
    await Promise.all([subscriber, ...publishers].map((c) => c.endAsync()))
  }
})
