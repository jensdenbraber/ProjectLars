// Checks a raw MQTT payload against its message's schema in contract.json.
// A JSON message's payload is parsed first, and one that isn't JSON is
// dropped. A text message's payload is checked as the string itself.
import Ajv2020 from 'ajv/dist/2020.js';
import contract from './contract.json' with { type: 'json' };

const ajv = new Ajv2020({ allErrors: true });
const validators = new Map();

export function checkPayload(messageName, raw) {
  const message = contract.messages[messageName];
  if (!message) {
    throw new Error(`${messageName} is not a message in contract.json`);
  }
  const validate = validatorFor(messageName, message);
  if (message.payload.format === 'text') {
    return result(validate, raw);
  }
  let value;
  try {
    value = JSON.parse(raw);
  } catch (error) {
    return { ok: false, errors: [{ message: `not JSON: ${error.message}` }] };
  }
  return result(validate, value);
}

function validatorFor(messageName, message) {
  if (!validators.has(messageName)) {
    validators.set(messageName, ajv.compile(message.payload.schema));
  }
  return validators.get(messageName);
}

function result(validate, value) {
  const ok = validate(value);
  return { ok, errors: ok ? [] : validate.errors };
}
