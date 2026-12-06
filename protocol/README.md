# protocol/

The MQTT contract between Lars's programs: every message they send each other, with a JSON Schema for its payload, and example payloads that every reader is tested against. The words used are in [GLOSSARY.md](../GLOSSARY.md).

- [`contract.json`](contract.json) lists every message by name.
- [`fixtures/`](fixtures/) holds example payloads for each message.
- [`payload.js`](payload.js) checks a raw payload against its message's schema. The tests use it.
- The tests in [`test/`](test/) check the contract and the fixtures. `protocol.yml` runs them.

Each program reads `contract.json` as it is. The Dashboard imports it, and the Pi's programs load it from their release folder. Only the firmware will get a generated header.

## A message

Each entry in `contract.json` has:

| Field | What it holds |
|---|---|
| `description` | What the message is, and when it's sent. |
| `topic` | Its topic, with parameters in braces: `camper/sensors/watertanklevels/{mac}/out`. |
| `parameters` | For each parameter in the topic, a `description` and a `pattern`. Empty when the topic has none. |
| `publisher`, `subscribers` | The programs that publish and read it. |
| `retained`, `qos` | How it's published. |
| `network_writable` | Whether Mosquitto's network listeners accept its publishes. Only the two Commands and the Fresh water Sensor's two messages are. `pi/`'s write grants must match. |
| `payload.format` | `json`, or `text` for a plain-text payload such as `connected <MAC>`. |
| `payload.schema` | A JSON Schema (draft 2020-12) for the payload: the fields Lars's programs use, with their type, the unit in `description`, and a range where one holds. For a `text` message, the schema describes the string, usually with a `pattern`. |

Other payload fields are allowed, so Zigbee2MQTT's extras pass: don't set `additionalProperties: false`. Message names and payload keys are snake_case.

## Fixtures

`fixtures/<message>/` holds payloads that every reader must accept, and `fixtures/<message>/invalid/` those every reader must drop.

- **One file is one payload,** byte for byte, less the one newline the file ends with. Use `.json` for a JSON payload and `.txt` for anything else.
- **Name a file for what it shows:** `below-zero.json`, `zigbee2mqtt-1x-online.txt`.
- **A payload captured from Lars** starts its name with `captured-` and the date: `captured-2027-01-15-todays-firmware.json`. There are none yet: the visit's MQTT recording adds them. The temperatures' `todays-dashboard-comment.json` is the example payload in a comment in today's Dashboard, not a capture.
- **Every message has at least one valid fixture.** A folder that names no message fails the tests.

## Adding or changing a message

1. Add or change its entry in `contract.json`.
2. Add fixtures: at least one valid payload, and under `invalid/` the payloads a reader must drop.
3. If it's network-writable, change `pi/`'s Mosquitto write grants in the same PR, and the test that lists the network-writable messages.
4. Run the checks:

   ```sh
   cd protocol
   npm ci
   npm test
   ```

**A message that flashed firmware publishes or reads changes in two steps.** The Fresh water Sensor is updated by USB only, so a push can leave its firmware behind.

1. Every reader accepts the old and the new shape, with fixtures for both.
2. The firmware is reflashed, and a capture of its output becomes a fixture.
3. The old shape and its fixtures go.

**A change in meaning gets a new field or topic name,** never the old one. The planned Fresh water fix (0 = empty, within 0–100) gets a new field, so a Dashboard pushed first can't read today's inverted `waterlevel` the new way.

**A message only between pushed programs,** such as the Dashboard and the pin service, changes in one commit: a push carries both from the same commit.

**No versions in topics or payloads.**

## Assumed until the visit

Zigbee2MQTT's base topic (`camper/sensors`) and its device names (`vriezer`, `koelkast`, `binnen`, `buiten`) are assumed until the visit to Lars checks them. If they differ, the temperatures' and `bridge/` topics change here before the first image.
