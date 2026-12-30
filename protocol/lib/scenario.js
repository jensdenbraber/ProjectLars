// Checks a scenario's messages against the contract: each is in contract.json
// and passes its schema. A published message marked `"valid": false` is one
// the pin service must drop, so it must fail its schema, and only then.
import { contract, accepts } from './contract.js'

function raw(name, payload) {
  return contract.messages[name].payload.format === 'text' ? payload : JSON.stringify(payload)
}

export function problems(scenario) {
  const found = []
  for (const step of scenario.steps) {
    const where = `step at ${step.at}`
    for (const event of step.in ?? []) {
      if (event.event !== 'publish') continue
      if (!contract.messages[event.message]) {
        found.push(`${where}: ${event.message} is not in the contract`)
        continue
      }
      const ok = accepts(event.message, raw(event.message, event.payload))
      const dropped = event.valid === false
      if (dropped && ok) found.push(`${where}: ${event.message} is marked invalid but passes its schema`)
      if (!dropped && !ok) found.push(`${where}: ${event.message} breaks its schema and is not marked invalid`)
    }
    for (const out of step.out ?? []) {
      if (!contract.messages[out.message]) {
        found.push(`${where}: ${out.message} is not in the contract`)
      } else if (!accepts(out.message, raw(out.message, out.payload))) {
        found.push(`${where}: expected ${out.message} breaks its schema`)
      }
    }
  }
  return found
}
