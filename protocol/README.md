# protocol/

The MQTT contract between Lars's programs: every message, its topic, who publishes and reads it, and the shape of its payload. It holds today's messages, the pin service's and the Panel's backlight, and the scenarios the pin service and the simulated Lars both replay.

## What's here

- [`contract.json`](contract.json) lists every message by name. Each has its `topic` (parameters in braces), `publisher` and `subscribers`, `retained` and `qos`, `network_writable` (whether the network listeners accept its publishes), its `last_will` if it has one, and its `payload`: a `format` (`json` or `text`) and a JSON Schema. Fields the schema doesn't list are allowed, so Zigbee2MQTT's extras pass. A schema may `$ref` the file's `definitions`.
- [`fixtures/<message>/`](fixtures/) holds example payloads, one per file, exactly as published. Valid ones sit at the top. Under `invalid/` are the payloads every reader must drop. A payload captured from Lars starts its file name with `captured-`, so it can be told from one written by hand.
- [`scenarios/`](scenarios/) holds the nineteen scenarios of the pin service, one file each, numbered as in the [Settings and pin service spec](https://github.com/jensdenbraber/ProjectLars/issues/162), section 6. Both the pin service's harness (Python) and the simulated Lars (TypeScript) replay them, so they are plain JSON:
  - `given`: `saved_mapping` (each Appliance's entry as saved, which may be invalid), `held_pins` (Pins another program holds at start) and `broker` (`up` or `down` at start). The Pin service's boot state is Uit; a scenario reaches any other state with its own steps.
  - `steps`: in order, each at `at` seconds after start. Its `in` events are `start`, `broker_up`, `broker_down`, `publish` (a `message` from the contract, its `payload` and `retained` flag; `"valid": false` marks one the pin service must drop), `pin_taken` (another program takes a `pin`), `clean_stop` and `crash`. Its `out` lists the messages expected in that step, in order: the `message`, its `payload` and the payload fields in `unchecked` that may differ (a version string). A message with `within_s` may come any time up to that many seconds later; a tick is 1 s.
  - Topic, retained flag and QoS come from the message's entry in `contract.json`. Both sides start their virtual clock at `2026-12-03T18:00:00.000Z`, so the timestamps are exact.
  - Only steps at or after `checked_from` are compared; earlier ones just set the scene. From then on nothing may be published on the topics of the messages the scenario lists, or of those in `silent`, beyond what it lists.
- [`live/listeners.js`](live/listeners.js) is the live check of the broker. Against a Mosquitto running [`pi/files/mosquitto/`](../pi/files/mosquitto/)'s config and ACL, it publishes an example of every message on each of the four listeners and checks that it arrives exactly when the listener is local-only or the message is `network_writable`. `protocol.yml`'s `broker` job runs it in a `debian:trixie` container; `npm run test:live` runs it against `MQTT_HOST` (default `127.0.0.1`). `npm test` also holds the ACL's write lines to the network-writable messages.
- [`generate.ts`](generate.ts) writes the firmware's header of `constexpr` topics and field names from `contract.json`. [`firmware/prebuild.ts`](../firmware/prebuild.ts) calls it before each build.
- [`test/`](test/) holds the checks. They need Node 26 (the repo's [`.nvmrc`](../.nvmrc)):

  ```sh
  cd protocol
  npm ci
  npm test    # node --test
  ```

  Every schema compiles, every message has a valid and an invalid fixture, every fixture passes or fails as its folder says, and every message in a scenario is in the contract and passes its schema (except those a scenario marks as dropped). The package has no runtime dependencies. [`protocol.yml`](../.github/workflows/protocol.yml) runs the checks on a PR.

## Adding a message

Add it to `contract.json`, with at least one valid fixture and the invalid ones every reader must drop. Each new message's ticket picks its topic.

## Changing a message

- **One that flashed firmware uses changes in two steps.** The Fresh water Sensor is updated over USB only, so a push can leave its firmware behind. First every reader accepts the old and the new shape, with fixtures for both. Then the firmware is reflashed and a capture is made, and the old shape and its fixtures go.
- **A change in meaning gets a new field or topic name,** never the old one. Fresh water's planned fix (0 = empty, within 0–100) gets a new field, so a Dashboard pushed first can't read today's inverted values the new way.
- **A message only between pushed programs** (the Dashboard and the pin service) changes in one commit.
- **No versions** in topics or payloads.
