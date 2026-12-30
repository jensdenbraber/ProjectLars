# protocol/

The MQTT contract between Lars's programs: every message, its topic, who publishes and reads it, and the shape of its payload. This is the first version, with today's messages. The pin service's and the backlight's join later.

## What's here

- [`contract.json`](contract.json) lists every message by name. Each has its `topic` (parameters in braces), `publisher` and `subscribers`, `retained` and `qos`, `network_writable` (whether the network listeners accept its publishes), and its `payload`: a `format` (`json` or `text`) and a JSON Schema. Fields the schema doesn't list are allowed, so Zigbee2MQTT's extras pass. A schema may `$ref` the file's `definitions`.
- [`fixtures/<message>/`](fixtures/) holds example payloads, one per file, exactly as published. Valid ones sit at the top. Under `invalid/` are the payloads every reader must drop. A payload captured from Lars starts its file name with `captured-`, so it can be told from one written by hand.
- [`generate.ts`](generate.ts) writes the firmware's header of `constexpr` topics and field names from `contract.json`. [`firmware/prebuild.ts`](../firmware/prebuild.ts) calls it before each build.
- [`test/`](test/) holds the checks. They need Node 26 (the repo's [`.nvmrc`](../.nvmrc)):

  ```sh
  cd protocol
  npm ci
  npm test    # node --test
  ```

  Every schema compiles, every message has a valid and an invalid fixture, and every fixture passes or fails as its folder says. The package has no runtime dependencies. [`protocol.yml`](../.github/workflows/protocol.yml) runs the checks on a PR.

## Adding a message

Add it to `contract.json`, with at least one valid fixture and the invalid ones every reader must drop. Each new message's ticket picks its topic.

## Changing a message

- **One that flashed firmware uses changes in two steps.** The Fresh water Sensor is updated over USB only, so a push can leave its firmware behind. First every reader accepts the old and the new shape, with fixtures for both. Then the firmware is reflashed and a capture is made, and the old shape and its fixtures go.
- **A change in meaning gets a new field or topic name,** never the old one. Fresh water's planned fix (0 = empty, within 0–100) gets a new field, so a Dashboard pushed first can't read today's inverted values the new way.
- **A message only between pushed programs** (the Dashboard and the pin service) changes in one commit.
- **No versions** in topics or payloads.
