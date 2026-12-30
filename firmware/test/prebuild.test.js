import { test } from 'node:test'
import assert from 'node:assert/strict'
import { parseSecrets, checkFilledIn, secretsHeader, versionHeader } from '../prebuild.ts'

test('comments and blank lines are skipped', () => {
  assert.deepEqual(parseSecrets('# c\n\nA=1\nB=x=y\n'), { A: '1', B: 'x=y' })
})

test('CRLF line endings stop the build', () => {
  assert.throws(() => parseSecrets('A=1\r\n'), /CRLF/)
})

test('a REPLACE_ME left in secrets.env stops the build', () => {
  assert.throws(() => checkFilledIn({ LARS_WIFI_SSID: 'REPLACE_ME' }), /LARS_WIFI_SSID/)
  checkFilledIn({ LARS_WIFI_SSID: 'Lars' })
})

test('the secrets header holds the Wi-Fi values, escaped', () => {
  const header = secretsHeader({ LARS_WIFI_SSID: 'Lars', LARS_WIFI_PASSWORD: 'a"b\\c' })
  assert.ok(header.includes('WIFI_SSID[] = "Lars";'))
  assert.ok(header.includes('WIFI_PASSWORD[] = "a\\"b\\\\c";'))
})

test('a Wi-Fi value missing from the secrets file is named', () => {
  assert.throws(() => secretsHeader({ LARS_WIFI_SSID: 'x' }), /LARS_WIFI_PASSWORD/)
})

test('the version header holds the version', () => {
  assert.ok(versionHeader('v2026.1.0-3-gabc').includes('FIRMWARE_VERSION[] = "v2026.1.0-3-gabc";'))
})
