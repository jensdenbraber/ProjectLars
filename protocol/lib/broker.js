// Reads pi/'s Mosquitto config and ACL file, for the checks that hold them to
// the contract.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { root } from './contract.js'

const mosquittoDir = join(root, '..', 'pi', 'files', 'mosquitto')

function lines(file) {
  return readFileSync(join(mosquittoDir, file), 'utf8')
    .split('\n')
    .map((l) => l.trim())
    .filter((l) => l !== '' && !l.startsWith('#'))
}

// The ACL file's rules: { read: [filters], write: [filters] }.
export function readAcl() {
  const acl = { read: [], write: [] }
  for (const line of lines('acl')) {
    const m = line.match(/^topic\s+(read|write|readwrite)\s+(\S+)$/)
    if (!m) throw new Error(`acl: unexpected line "${line}"`)
    if (m[1] !== 'write') acl.read.push(m[2])
    if (m[1] !== 'read') acl.write.push(m[2])
  }
  return acl
}

// The config's options before the first listener, and each listener's:
// { global: [[key, value]], listeners: [{ port, bind, options: Map }] }.
export function readConfig() {
  const config = { global: [], listeners: [] }
  for (const line of lines('mosquitto.conf')) {
    const [key, ...rest] = line.split(/\s+/)
    if (key === 'listener') {
      config.listeners.push({ port: Number(rest[0]), bind: rest[1] ?? null, options: new Map() })
    } else if (config.listeners.length === 0) {
      config.global.push([key, rest.join(' ')])
    } else {
      config.listeners.at(-1).options.set(key, rest.join(' '))
    }
  }
  return config
}
