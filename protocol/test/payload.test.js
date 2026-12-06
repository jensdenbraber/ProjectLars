// checkPayload: how a raw payload is judged against its message in contract.json.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { checkPayload } from '../payload.js';

test('a Fresh water level as the Sensor publishes it is accepted', () => {
  const raw = '{"micros":123,"counter":4,"client":"48:3f:da:c:74:fe","waterlevel":57}';
  assert.equal(checkPayload('fresh_water_level', raw).ok, true);
});

test('a payload that is not JSON is dropped for a JSON message', () => {
  assert.equal(checkPayload('fresh_water_level', 'online').ok, false);
});

test('a text message is checked as the string itself', () => {
  assert.equal(checkPayload('fresh_water_sensor_connected', 'connected 48:3f:da:c:74:fe').ok, true);
  assert.equal(checkPayload('fresh_water_sensor_connected', 'connected').ok, false);
});

test('a message not in contract.json is an error, not a dropped payload', () => {
  assert.throws(() => checkPayload('no_such_message', '{}'), /no_such_message/);
});
