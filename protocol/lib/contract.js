// Loads contract.json and checks raw MQTT payloads against their message's
// schema. A JSON message's payload is parsed first, and one that isn't JSON is
// dropped. A text message's payload is checked as the string itself.
import { readFileSync } from 'node:fs'
import { join, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'
import Ajv2019 from 'ajv/dist/2019.js'

export const root = join(dirname(fileURLToPath(import.meta.url)), '..')
export const contract = JSON.parse(readFileSync(join(root, 'contract.json'), 'utf8'))
export const messages = Object.entries(contract.messages)

const ajv = new Ajv2019({ allErrors: true, strict: false })

// The schemas `$ref` "#/definitions/...", so each is compiled inside a
// wrapper that carries the file's definitions.
export const validators = new Map(
  messages.map(([name, m]) => [
    name,
    ajv.compile({ definitions: contract.definitions ?? {}, ...m.payload.schema }),
  ]),
)

export function accepts(name, raw) {
  const m = contract.messages[name]
  if (!m) throw new Error(`${name} is not a message in contract.json`)
  const validate = validators.get(name)
  if (m.payload.format === 'text') return validate(raw)
  let value
  try {
    value = JSON.parse(raw)
  } catch {
    return false
  }
  return validate(value)
}

// A message's topic as an MQTT topic filter: each {parameter} is a `+`, as
// in Mosquitto's ACL lines.
export function topicFilter(topic) {
  return topic.replace(/\{[^}]+\}/g, '+')
}

// A topic a client can publish to: each {parameter} gets a sample value.
export function sampleTopic(topic) {
  return topic.replace(/\{[^}]+\}/g, 'sample')
}
