import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { root } from '../lib/contract.js'
import { problems } from '../lib/scenario.js'

const dir = join(root, 'scenarios')
const files = readdirSync(dir).filter((f) => f.endsWith('.json')).sort()
const scenarios = files.map((f) => [f, JSON.parse(readFileSync(join(dir, f), 'utf8'))])

test('the nineteen scenarios are all there, numbered like their files', () => {
  assert.equal(files.length, 19)
  scenarios.forEach(([file, s], i) => {
    assert.equal(s.number, i + 1, file)
    assert.ok(file.startsWith(String(i + 1).padStart(2, '0') + '-'), file)
  })
})

for (const [file, scenario] of scenarios) {
  test(`${file}: every message is in the contract and passes its schema`, () => {
    assert.deepEqual(problems(scenario), [])
  })
}

test('a scenario message that breaks its schema fails the check', () => {
  const broken = structuredClone(scenarios[1][1])
  broken.steps[1].out[0].payload = { state: 'on' } // no changed_at or reported_at
  assert.equal(problems(broken).length, 1)

  const worse = structuredClone(scenarios[1][1])
  worse.steps[1].in[0].payload = { state: '50_degrees' } // not a water pump Position
  assert.equal(problems(worse).length, 1)

  const unknown = structuredClone(scenarios[1][1])
  unknown.steps[1].out[0].message = 'fridge_state'
  assert.equal(problems(unknown).length, 1)
})

test('a dropped message must be marked invalid, and only then', () => {
  const dropped = scenarios.find(([f]) => f.includes('dropped-commands'))[1]
  const marked = structuredClone(dropped)
  assert.deepEqual(problems(marked), [])
  delete marked.steps[2].in[0].valid
  assert.equal(problems(marked).length, 1)
})
