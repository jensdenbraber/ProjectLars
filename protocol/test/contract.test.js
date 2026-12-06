// contract.json itself: every message is complete, its topic's parameters are
// described, and its schema compiles.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import Ajv2020 from 'ajv/dist/2020.js';
import contract from '../contract.json' with { type: 'json' };

const messages = Object.entries(contract.messages);

test('message names are snake_case', () => {
  for (const [name] of messages) {
    assert.match(name, /^[a-z][a-z0-9]*(_[a-z0-9]+)*$/, name);
  }
});

for (const [name, message] of messages) {
  test(`${name} has every field a message needs`, () => {
    assert.equal(typeof message.description, 'string');
    assert.equal(typeof message.topic, 'string');
    assert.equal(typeof message.publisher, 'string');
    assert.ok(Array.isArray(message.subscribers), 'subscribers is a list');
    assert.equal(typeof message.retained, 'boolean');
    assert.ok([0, 1, 2].includes(message.qos), 'qos is 0, 1 or 2');
    assert.equal(typeof message.network_writable, 'boolean');
    assert.ok(['json', 'text'].includes(message.payload?.format), 'payload.format is json or text');
    assert.equal(typeof message.payload.schema, 'object');
  });

  test(`${name}'s topic parameters are each described, with a pattern that compiles`, () => {
    const inTopic = [...message.topic.matchAll(/\{([^}]+)\}/g)].map((m) => m[1]).sort();
    assert.deepEqual(Object.keys(message.parameters ?? {}).sort(), inTopic);
    for (const parameter of Object.values(message.parameters ?? {})) {
      assert.equal(typeof parameter.description, 'string');
      assert.doesNotThrow(() => new RegExp(parameter.pattern));
    }
  });

  test(`${name}'s topic has no MQTT wildcards`, () => {
    assert.doesNotMatch(message.topic, /[+#]/);
  });

  test(`${name}'s schema compiles`, () => {
    // Strict mode turns an unknown keyword, such as a typo, into an error.
    assert.doesNotThrow(() => new Ajv2020({ strict: true }).compile(message.payload.schema));
  });
}

test('no two messages share a topic', () => {
  const topics = messages.map(([, message]) => message.topic);
  assert.deepEqual(topics.filter((topic, i) => topics.indexOf(topic) !== i), []);
});

test('only the two Commands and the Fresh water Sensor\'s two messages are network-writable', () => {
  // pi/'s Mosquitto grants the network listeners writes to exactly these.
  const writable = messages.filter(([, message]) => message.network_writable).map(([name]) => name);
  assert.deepEqual(writable.sort(), [
    'boiler_command',
    'fresh_water_level',
    'fresh_water_sensor_connected',
    'waterpump_command',
  ]);
});
