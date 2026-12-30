import { test } from 'node:test'
import assert from 'node:assert/strict'
import { generateHeader, loadContract } from '../generate.ts'

const header = generateHeader(loadContract())

test('the Fresh water Sensor level topic is split around its MAC address', () => {
  assert.match(header, /FRESH_WATER_LEVEL_TOPIC_BEFORE_PARAM\[\] = "camper\/sensors\/watertanklevels\/";/)
  assert.match(header, /FRESH_WATER_LEVEL_TOPIC_AFTER_PARAM\[\] = "\/out";/)
})

test('the connected announcement topic has no parameter', () => {
  assert.match(header, /FRESH_WATER_SENSOR_CONNECTED_TOPIC\[\] = "camper\/sensors\/watertanklevels";/)
})

test('every field of the level payload gets a name', () => {
  for (const field of ['waterlevel', 'client', 'counter', 'micros']) {
    assert.ok(header.includes(`FRESH_WATER_LEVEL_FIELD_${field.toUpperCase()}[] = "${field}";`))
  }
})

test('only messages a Sensor publishes are in the header', () => {
  assert.doesNotMatch(header, /BOILER|ZIGBEE|FREEZER/)
})

test('a topic with two parameters is refused', () => {
  const contract = {
    messages: {
      bad: { topic: 'a/{x}/{y}', publisher: 'Fresh water Sensor', payload: { format: 'json', schema: {} } },
    },
  }
  assert.throws(() => generateHeader(contract), /more than one parameter/)
})
