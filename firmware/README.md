# firmware/

The firmware in Lars's Sensors, one folder per sketch: `firmware/<Sketch>/<Sketch>.ino` with a `sketch.yaml`. Today there's one, [`FreshWaterLevel/`](FreshWaterLevel/).

## How a sketch builds

[`prebuild.ts`](prebuild.ts) writes three headers into the sketch folder. All three are git-ignored, and no tracked file holds a Wi-Fi value:

- `secrets.h`: Lars's Wi-Fi name and password, from `secrets.env` at the repo root (CI uses `secrets.example.env`);
- `version.h`: the commit's `git describe --match 'v[0-9]*' --always`, which the sketch prints over USB serial at boot;
- `protocol.h`: the topics and field names, from [`protocol/contract.json`](../protocol/contract.json) through [`protocol/generate.ts`](../protocol/generate.ts).

Then `arduino-cli compile --profile` builds the sketch with the board, core and libraries pinned in its `sketch.yaml`. [`firmware.yml`](../.github/workflows/firmware.yml) does exactly this for every `firmware/*/sketch.yaml` on a PR, from the placeholders, and keeps no binary.

## Building and flashing over USB

You need Node 26 (the repo's [`.nvmrc`](../.nvmrc)) and [arduino-cli](https://arduino.github.io/arduino-cli/). No `npm install`.

```sh
node firmware/prebuild.ts firmware/FreshWaterLevel
arduino-cli compile --profile default firmware/FreshWaterLevel
arduino-cli upload --profile default --port <port> firmware/FreshWaterLevel
```

The build stops on CRLF line endings or a `REPLACE_ME` left in `secrets.env`. The Fresh water Sensor is updated over USB until it has OTA.

A `.bin` built from the real `secrets.env` holds Lars's Wi-Fi password: build and flash it on the laptop only, and never publish it. A Windows clone used to flash gets its own `secrets.env`, filled in from the password manager.

## Bumping the core and libraries

The esp8266 core and PubSubClient are pinned in each `sketch.yaml` and bumped by hand: Dependabot has no Arduino ecosystem.

## Checks

```sh
cd firmware
npm test    # node --test
```
