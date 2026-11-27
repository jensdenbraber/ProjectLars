# What data does Lars publish today?

Research for [What data does Lars publish today?](https://github.com/jensdenbraber/ProjectLars/issues/70), on the map [Dashboard UX redesign spec](https://github.com/jensdenbraber/ProjectLars/issues/68).

**Question:** What does Lars publish over MQTT today, and what does the Dashboard send to it? For each sensor and actuator: topic, direction, payload fields and units, update frequency, and for actuators (boiler, water pump) whether they report their actual state back. Which planned sensors already have firmware or topics? Which gaps can only be checked on the live broker in Lars?

**Researched:** 2026-11-27, from source only. The live broker in Lars was not reachable, so everything below is what the code says, not what was seen on the wire.

**Sources read (pinned commits):**

| Repo | Commit | What's there |
|---|---|---|
| `ProjectLars` (this repo) | `dev` @ [`ee84b5a`](https://github.com/jensdenbraber/ProjectLars/tree/ee84b5ae716265b565deef54771a51dcde92a786), plus all branches and full history | The Dashboard |
| `ProjectLars.Devices` | `main` @ [`412dfdb`](https://github.com/jensdenbraber/ProjectLars.Devices/tree/412dfdb3df96e52582926908de964211192081ce), the only branch | One ESP8266 sketch, `WaterTankLevels`, and two older HTTP versions under `old/` |
| `ProjectLars.OS` | `main` @ [`3d2bcb8`](https://github.com/jensdenbraber/ProjectLars.OS/tree/3d2bcb812e7cc74eedaf7c056e7f8a2d94255418), the only branch | Only a two-line README. No broker, Zigbee2MQTT or actuator config |

Link shorthands used below: **PL** = `ProjectLars` at `ee84b5a`, **DV** = `ProjectLars.Devices` at `412dfdb`.

---

## Answer in brief

- **Five things reach the Dashboard from Lars today:** the Fresh water level, plus four temperatures (freezer, fridge, indoor, outdoor).
- **The Dashboard sends two kinds of command:** boiler (`off` / `50_degrees` / `70_degrees`) and water pump (`on` / `off`).
- **Only one device has firmware in source control:** the Fresh water tank sensor (ESP8266). The temperature payloads have the shape Zigbee2MQTT uses. Nothing in any repo consumes the boiler and water pump commands. That code, and the broker and Zigbee2MQTT config, are not in Git.
- **Do the actuators report their state back?** Source can't tell. The Dashboard listens to no actuator state topic today. Until late 2023 it subscribed to `camper/actuators/boiler/out` and `camper/actuators/waterpump/out`, expecting `{"state": …}`. So an echo was at least designed, maybe implemented. Only the live broker can confirm it.
- **Planned sensors:** none have firmware. Gas has a placeholder topic in dead code. The Gray water, Leisure battery and Starter battery placeholders all point at the Fresh water topic. Battery charging, solar charging and shore power appear nowhere.
- **Notable problems the redesign has to plan around:**
  - The boiler sends `off` every time a Dashboard connects.
  - The intended QoS 2 is silently QoS 0.
  - A build of current `dev` sends `"state": "undefined"`: one boiler message per load and nothing after, and `undefined` on every pump toggle. Verified by building. See [Boiler and water pump commands are broken on `dev`](#boiler-and-water-pump-commands-are-broken-on-dev).
  - The Fresh water value is retained and has no timestamp or last-will, so a dead sensor looks alive.

---

## Broker and connection

| Fact | Source |
|---|---|
| The Dashboard connects to `ws://raspberrypi4:9001` (MQTT over WebSockets) with `keepalive: 0` | PL [`src/pages/App.js` L22](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/pages/App.js#L22) |
| The client is mqtt.js (`mqtt` `^5.1.3`). Default options, so MQTT 3.1.1, auto-reconnect, no credentials | PL [`package.json`](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/package.json), [`src/hooks/mqtt/Connection.js` L23](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/hooks/mqtt/Connection.js#L23) |
| Every subscription is QoS 0: `UseSubscription(topic, options = {})` passes `{}` | PL [`src/hooks/mqtt/UseSubscription.js` L5–L12](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/hooks/mqtt/UseSubscription.js#L5-L12) |
| Payloads reach components as strings, and each component calls `JSON.parse` itself. No `parserMethod` is passed | PL [`UseSubscription.js` L19](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/hooks/mqtt/UseSubscription.js#L19) |
| The Fresh water firmware connects to `192.168.68.69:1883` (plain TCP) | DV [`EmbeddedDevices/WaterTankLevels/config.h` L4–L5](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/config.h#L4-L5) |
| The Dashboard has used other broker addresses: `ws://192.168.68.53:9001` and `ws://localhost:9001` (`master`, the 3D-model branch). The current `ws://raspberrypi4:9001` came in [`6263b66`](https://github.com/jensdenbraber/ProjectLars/commit/6263b66) (2023-10-25, "use system name as brokerurl") | `git grep` on `origin/master`, `origin/37-3d-model-version-branch`; `git log -S raspberrypi4` |

Whether `192.168.68.69:1883` and `raspberrypi4:9001` are the same Mosquitto (or other broker), with a TCP and a WebSocket listener, is not in any repo. See [Gaps](#gaps-only-the-live-broker-in-lars-can-answer).

---

## Topics in use today (rendered by the Dashboard)

`src/pages/App.js` renders `layouts/WaterTankLevels` (which holds `CleanWater` and `components/water/WaterPump`), `components/lpg/Boiler`, `layouts/Temperatures` (four temperature components) and `Clock`. Everything else in `src/layouts` and `src/components` is dead code: see [Dead code](#dead-code-not-rendered-from-srcpagesappjs).

| What | Topic | Direction | Payload | Update frequency | Source |
|---|---|---|---|---|---|
| **Fresh water level** | `camper/sensors/watertanklevels/48:3f:da:c:74:fe/out` | Published by Lars (ESP8266) | JSON `{"micros": <µs since boot>, "counter": <msgs since boot>, "client": "<MAC>", "waterlevel": <integer %>}`. The Dashboard reads only `waterlevel` | About every 5 s. **Retained** | DV [`WaterTankLevels.ino` L27, L164–L190](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L164-L190); PL [`CleanWater.js` L7–L19](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/water/waterTankLevels/CleanWater.js#L7-L19) |
| **Freezer temperature** | `camper/sensors/vriezer` | Published by Lars (Zigbee sensor, probably through Zigbee2MQTT) | JSON. Sample in code: `{"battery":74,"humidity":85.57,"linkquality":57,"pressure":1025,"temperature":-10.42,"voltage":2955}`. The Dashboard reads only `temperature` | Device-driven. Not in source | PL [`Freezer.js` L7–L17](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/temperatures/Freezer.js#L7-L17) |
| **Fridge temperature** | `camper/sensors/koelkast` | Published by Lars (same as above) | Same shape | Same | PL [`Refrigerator.js` L7–L17](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/temperatures/Refrigerator.js#L7-L17) |
| **Indoor temperature** | `camper/sensors/binnen` | Published by Lars (same as above) | Same shape | Same | PL [`Indoor.js` L7–L17](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/temperatures/Indoor.js#L7-L17) |
| **Outdoor temperature** | `camper/sensors/buiten` | Published by Lars (same as above) | Same shape | Same | PL [`Outdoor.js` L7–L17](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/temperatures/Outdoor.js#L7-L17) |
| **Boiler command** | `camper/actuators/boiler/in` | Sent by Dashboard | JSON `{ "state": "off" \| "50_degrees" \| "70_degrees" }` (as intended; see the broken-on-`dev` section) | Sent when the Dashboard connects, then on every state change. QoS 0, not retained | PL [`Boiler.js` L9–L32](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/lpg/Boiler.js#L9-L32), [`constants/BoilerStates`](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/constants/BoilerStates) |
| **Water pump command** | `camper/actuators/waterpump/in` | Sent by Dashboard | JSON `{ "id": <Date.now() ms>, "state": "on" \| "off" }` (as intended) | Only when someone toggles the switch. QoS 0, not retained | PL [`WaterPump.js` L8–L29](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/water/WaterPump.js#L8-L29), [`constants/WaterPumpStates.js`](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/constants/WaterPumpStates.js) |

The **clock** is the browser's local time (`setInterval` every 1 s), not MQTT: PL [`Clock.js`](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/Clock.js).

### Other topics the Fresh water sensor uses (not used by the Dashboard)

| Topic | Direction | Payload | Source |
|---|---|---|---|
| `camper/sensors/watertanklevels` | Published by Lars on every (re)connect, **retained** | Plain text `connected <MAC>`, not JSON | DV [`WaterTankLevels.ino` L120](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L120) |
| `camper/sensors/watertanklevels/<MAC>/in` | Subscribed by the sensor | If the first character is `1` the on-board LED turns on, otherwise off. A debug hook only | DV [`WaterTankLevels.ino` L55–L77, L123–L128](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L55-L77) |

---

## Per sensor and actuator detail

### Fresh water level (ESP8266, `ProjectLars.Devices`)

- **Hardware and topic.** Wemos D1 (ESP8266) with PubSubClient. The CI compiles for `esp8266:esp8266:d1`: DV [`.github/workflows/embedded_devices.yml`](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/.github/workflows/embedded_devices.yml). The topic is `<root>/<MAC>/out`, root `camper/sensors/watertanklevels`: DV [`config.h` L9](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/config.h#L9).
- **The MAC is formatted without zero padding.** `String(mac[i], 16)` produces `48:3f:da:c:74:fe`, not `…:0c:…`. The Dashboard hard-codes exactly this one device's MAC, so a replacement board would publish to a different topic: DV [`WaterTankLevels.ino` L79–L96](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L79-L96).
- **One tank only.** There is one analog input (`A0`). The Dashboard labels the value "Schoon water tank" / "Clean", so it is the **Fresh water** tank: PL [`layouts/WaterTankLevels.js` L12–L15](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/layouts/WaterTankLevels.js#L12-L15).
- **`waterlevel` is an integer** from Arduino `map(analogRead(A0), 192, 0, 0, 100)`: DV [`WaterTankLevels.ino` L98–L102](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L98-L102), constants in [`config.h` L11–L12](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/config.h#L11-L12). Two caveats:
  - **Unclamped.** `map()` doesn't constrain. Any reading above 192 (the ESP8266 ADC goes to 1023) gives a **negative** percentage, down to about −432. The older HTTP versions clamped to 0–100 (`max`/`min`): DV [`old/WaterTankLevels/WaterTankLevels.ino` L45–L48](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/old/WaterTankLevels/WaterTankLevels.ino#L45-L48). The MQTT version dropped the clamp.
  - **The direction looks inverted.** The constant called "full" (192) maps to **0**, and "empty" (0) maps to **100**. Either the constant names are swapped or the value means "percent empty". Only a look at a known-full or known-empty tank in Lars can settle it.
- **Frequency.** The loop publishes when `millis() - lastMsg > 5000`, so about every 5 s: DV [`WaterTankLevels.ino` L27, L164–L166](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L164-L166).
- **Retained, with no liveness signal.** The firmware calls `client.publish(topic, payload, true)` (retained) and `client.connect(clientId)` with **no last-will**. It has no wall-clock timestamp: `micros` is time since boot and wraps after about 71 minutes. So a Dashboard that connects gets the last value straight away even if the sensor has been dead for days. The only staleness signal is `counter` or `micros` not changing: DV [`WaterTankLevels.ino` L116, L169–L190](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L169-L190).
- **Is the committed firmware what's flashed?** Unknown. The repo was last touched 2021-11-01.

### Temperatures (freezer, fridge, indoor, outdoor)

- **No firmware in any repo.** Evidence they come from Zigbee sensors via **Zigbee2MQTT**:
  - The sample payload in the code has `linkquality`, a Zigbee2MQTT field: PL [`Freezer.js` L16](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/temperatures/Freezer.js#L16).
  - Older Dashboard versions subscribed to `zigbee2mqtt/Vriezer`, `zigbee2mqtt/Koelkast`, `zigbee2mqtt/Binnen` and `zigbee2mqtt/Buiten` (repo history, e.g. `git log -p -S "zigbee2mqtt/Binnen"`).
  - Zigbee2MQTT publishes device state to `<base_topic>/<FRIENDLY_NAME>` ([Zigbee2MQTT: MQTT topics and messages](https://www.zigbee2mqtt.io/guide/usage/mqtt_topics_and_messages.html)), and `base_topic` defaults to `zigbee2mqtt` ([Zigbee2MQTT: MQTT configuration](https://www.zigbee2mqtt.io/guide/configuration/mqtt.html)).
  - Today's topics, `camper/sensors/<dutch name>`, therefore suggest that `base_topic` was changed to `camper/sensors` and the friendly names were lowercased. That is an inference. The Zigbee2MQTT config is not in `ProjectLars.OS`.
- **Payload fields and units.** The sample matches the exposes of the Aqara WSDCGQ11LM temperature/humidity/pressure sensor ([Zigbee2MQTT: WSDCGQ11LM](https://www.zigbee2mqtt.io/devices/WSDCGQ11LM.html)). The device model is an inference from the field set; the units come from that page.

  | Field | Unit | Used by the Dashboard? |
  |---|---|---|
  | `temperature` | °C | Yes |
  | `humidity` | % RH | No |
  | `pressure` | hPa | No |
  | `battery` | % (0–100; may take up to 24 h to report) | No |
  | `voltage` | mV (battery voltage) | No |
  | `linkquality` | LQI (signal; under about 20 is weak) | No |

- **Frequency.** Device-driven. The Zigbee2MQTT device page gives no interval, and nothing in source sets one.
- **Retained or not?** Not in source. Zigbee2MQTT documents retained messages for its `bridge/*` topics; per-device retain is a config option. Unknown.
- **The same sample comment is pasted into all four components.** `-10.42 °C` looks like the freezer, so the sample may not be representative of every sensor.

### Boiler (actuator)

- **Topic and payload.** The Dashboard sends to `camper/actuators/boiler/in` with `{ "state": "<state>" }`. The intended states are `off`, `50_degrees` and `70_degrees`. Two switches, "50 graden" and "70 graden", are mutually exclusive, and both off means `off`: PL [`Boiler.js`](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/lpg/Boiler.js), [`constants/BoilerStates`](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/constants/BoilerStates).
- **It sends on connect, not only on touch.** The publish sits in a `useEffect` keyed on `[boilerState, client]`, so it fires as soon as the MQTT client is set. The Panel booting, the "Refresh page" button, or a Phone opening the Dashboard each send the initial state, `off`. If the consumer obeys, **opening the Dashboard anywhere turns the boiler off**: PL [`Boiler.js` L14–L18](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/lpg/Boiler.js#L14-L18), [`App.js` L80](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/pages/App.js#L80).
- **QoS is 0, not the intended 2.** The call is `client.publish(topic, msg, 2)`. mqtt.js's third argument is an options *object* (`{ qos, retain, … }`), and the client spreads it over its defaults (`{ qos: 0, retain: false, dup: false }`). A bare number contributes nothing, so the message goes out as QoS 0, not retained. See [mqtt.js check](#mqttjs-check) below.
- **Actual state reported back?** The Dashboard subscribes to nothing for the boiler today, and no code in any repo consumes `/in` or publishes a boiler state. See [Actuator state echo](#actuator-state-echo-what-history-tells-us).
- **Hardware, from history.** The 2021 Tkinter `dashboard.py`, which drove GPIO directly before MQTT, used two relays: boiler 50 °C on GPIO 18 ("relais_1") and boiler 70 °C on GPIO 10 ("relais_2"). It also had a 1 s delay to switch one off before the other: PL history, [`dashboard.py` at `8c12c97`](https://github.com/jensdenbraber/ProjectLars/blob/8c12c97f19c6f16102e1444cc079474f807947c0/dashboard.py), deleted in `eede0d2` (2021-11-01).

### Water pump (actuator)

- **Topic and payload.** The Dashboard sends to `camper/actuators/waterpump/in` with `{ "id": <epoch ms>, "state": "on" | "off" }`. It sends only when the switch is toggled, not on connect: PL [`WaterPump.js` L25–L30](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/water/WaterPump.js#L25-L30).
- **The state logic is double-inverted but comes out right (as intended).** The effect stores the *opposite* of the switch, and `handleChange` publishes the *previous render's* value. Switching on sends `on`, switching off sends `off`.
- **The switch always starts at off** on every Dashboard load, whatever the pump is really doing.
- **QoS** is 0 for the same `publish(…, 2)` reason as the boiler.
- **Hardware, from history.** The water pump is relay 3 on GPIO 4 in the 2021 `dashboard.py`. A fourth relay ("relais_4", GPIO 17) existed with no assigned function.

### Boiler and water pump commands are broken on `dev`

The 2024-02-18 "refactoring" commit ([`1e3d588`](https://github.com/jensdenbraber/ProjectLars/commit/1e3d5881687ba901ddeea99dcef1fae6ef605a58)) moved the state names into `src/constants/`. Two import mistakes followed:

1. The boiler constants file is **`src/constants/BoilerStates` with no `.js` extension**, and it has only a *named* export (`export const BoilerStates`). `Boiler.js` uses a *default* import: `import BoilerStates from '../../constants/BoilerStates'`.
2. `WaterPump.js` imports **`WaterPumpStates from '../../constants/BoilerStates'`**, which is the wrong file, also as a default import.

**Verified by building `dev` @ `ee84b5a`.** The build ran in a scratch copy (`npm ci --ignore-scripts`, then `react-scripts build`, CRA 5.0.1) and compiled with no warnings.
- **What webpack does.** It treats the extensionless `BoilerStates` file as a static asset and emits it as `build/static/media/BoilerStates.060f54cb239672f4cc9c`. Both default imports become that asset's **URL string**. The bundle has `const so=n.p+"static/media/BoilerStates.060f54cb239672f4cc9c"`, followed by `useState(so.Off)`, `so.d50`, `so.On` and so on.
- **Result.** Every `BoilerStates.Off/d50/d70` and every `WaterPumpStates.On/Off` is `undefined`.

What goes on the wire as a result:

- **Boiler:** exactly **one** message per Dashboard load, `{ "state": "undefined" }`, sent when the MQTT client first connects. Toggling 50 or 70 changes the state from `undefined` to `undefined`, so React re-runs nothing and **no further boiler message is ever sent**.
- **Water pump:** every toggle sends `{ "id": <ms>, "state": "undefined" }`.

So a Panel running a build of current `dev` cannot control either actuator from the Dashboard. The topics and the intended payloads in the table above are what the code was written to send, and what pre-refactor builds do send.

The local `build/` folder in the maintainer's working copy (gitignored, dated 2024-02-08) predates this refactor. It still has the boiler states inline (`off` / `50_degrees` / `70_degrees`) and publishes to the same topics, so a Panel running an early-2024 build would not have this bug. Which build actually runs on the Panel is a [gap](#gaps-only-the-live-broker-in-lars-can-answer).

### Actuator state echo: what history tells us

- **Today:** the Dashboard has **no subscription** to any actuator state topic. Its switches are local UI state only. They start at off on every load and never reflect the real relays.
- **Until late 2023:** both actuator components subscribed to `<actuator>/out` and parsed `{"state": …}`, showing it as a "Boiler status" / "Water pump status" snackbar or console log. The values never drove the switches.
  - Boiler subscription: in place since May 2022 (commit [`76af8e5`](https://github.com/jensdenbraber/ProjectLars/commit/76af8e5) on the 3D-model branch, then [`3e919ad`](https://github.com/jensdenbraber/ProjectLars/commit/3e919adb40c94afa0bccf28c02f332806f178feb), "Start of the new UI", 2022-06-30, both subscribing to `camper/actuators/boiler/` + `out`), commented out in [`d5b5f80`](https://github.com/jensdenbraber/ProjectLars/commit/d5b5f803991b9bb9518b2f47b0979f2b4bc4e9d2) (2023-11-27), deleted in [`2e0a053`](https://github.com/jensdenbraber/ProjectLars/commit/2e0a053bda757e819a60adb431748823663aa761) (2023-12-08).
  - Water pump `camper/actuators/waterpump/out` subscription: removed in [`2d7d18c`](https://github.com/jensdenbraber/ProjectLars/commit/2d7d18cdf8d706b83cf4e5566d2a734a9410a94c) (2023-12-08, "remove obsolete code"). The last version with it is [`WaterPump.js` at `2e0a053`, L14–L34](https://github.com/jensdenbraber/ProjectLars/blob/2e0a053bda757e819a60adb431748823663aa761/src/components/water/WaterPump.js#L14-L34).
- **Conclusion from source:** an `/out` state echo was **designed**, and possibly implemented by the unversioned controller on the Pi. Whether anything publishes `camper/actuators/boiler/out` or `camper/actuators/waterpump/out` today, and whether it reports the *real relay state* or just acknowledges the command, **cannot be determined from any repo**. Treat it as unconfirmed.
- **No consumer in source.** No code that subscribes to `camper/actuators/+/in` exists in `ProjectLars`, `ProjectLars.Devices` or `ProjectLars.OS` (README only). The only GPIO code ever versioned is the 2021 `dashboard.py` (direct GPIO, no MQTT) and a commented-out `onoff` experiment in 2022 ([`6c0a19d`](https://github.com/jensdenbraber/ProjectLars/commit/6c0a19d16104e2449a1aec59179afddf86a41341), "mqtt and gpio test code").

---

## Planned sensors: firmware or topics today?

| Planned sensor | Firmware? | Topic? | Notes and source |
|---|---|---|---|
| **Gray water level** | No | No real topic | Dead `GrayWater.js` subscribes to the **Fresh water** topic `camper/sensors/watertanklevels/48:3f:da:c:74:fe/out` as a placeholder and reads `waterlevel`. It also has a "Verwarmingselement" (heating element) switch that only changes local state and publishes nothing: PL [`GrayWater.js`](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/water/waterTankLevels/GrayWater.js). The firmware has one analog input, so one tank |
| **Leisure battery** | No | No real topic | Dead `HouseholdBattery.js` ("Huishoud accu") subscribes to the **Fresh water** topic and reads a `batterylevel` field (%) that the firmware never sends: PL [`HouseholdBattery.js`](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/power/HouseholdBattery.js) |
| **Starter battery** | No | No real topic | Dead `StartingBattery.js` ("Start accu"). Same placeholder topic and `batterylevel` field: PL [`StartingBattery.js`](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/power/StartingBattery.js) |
| **Battery charging** | No | No | No mention in any repo or in the full history of the three repos (searched for charg/laad/solar/zonne/shore/walstroom/victron) |
| **Solar charging** | No | No | As above |
| **Shore power connection and usage** | No | No | As above |
| **Gas (LPG) level** | No | Placeholder only | Dead `GasLevels.js` subscribes to `camper/sensors/gaslevels/48:3f:da:c:74:fe/out` and reads `gaslevel` (%). It reuses the Fresh water sensor's MAC, so it is a copy-paste placeholder, not a real device: PL [`GasLevels.js`](https://github.com/jensdenbraber/ProjectLars/blob/ee84b5ae716265b565deef54771a51dcde92a786/src/components/lpg/gas/GasLevels.js) |

The dead placeholders also use an older `props.connection.subscribe(…)` / `props.connection.payload` API that the current hooks no longer provide, so none of them would work if rendered.

Unused data that **is** already published and could feed the redesign: temperature-sensor `humidity`, `pressure`, `battery` (sensor battery %, useful for a "replace sensor battery" hint) and `linkquality`. From the Fresh water sensor, `counter` and `micros` could serve as a liveness hint.

---

## Dead code (not rendered from `src/pages/App.js`)

| File | What it would show or do | Why it's dead |
|---|---|---|
| `src/layouts/Camper.js` | Camper picture with a Fresh water overlay and clock | Not imported by `App.js`. Imports non-existent `CleanWaterContent` and `../components/FloatingBox2` |
| `src/layouts/HeadsUpDisplay.js` | The old 3D-view HUD | Not imported. Imports `./Water/…`, `./Power/…` and others that don't exist |
| `src/layouts/Lpg.js` | Boiler plus a commented-out gas level | Not imported (`App.js` renders `components/lpg/Boiler` directly) |
| `src/layouts/NighLight.js` | Full-screen black clock and logo | Not imported. Imports `../polarbear.svg`, which lives at `src/assets/` |
| `src/layouts/PowerLevels.js` | Starter battery and Leisure battery placeholders | Not imported |
| `src/layouts/WaterPump.js` | "Waterpomp" label around the pump switch | Not imported (the rendered `layouts/WaterTankLevels.js` uses `components/water/WaterPump` directly) |
| `src/layouts/FloatingBox2.js` | Positioning helper | Only used by dead layouts |
| `src/components/water/waterTankLevels/GrayWater.js`, `power/*`, `lpg/gas/GasLevels.js` | See [Planned sensors](#planned-sensors-firmware-or-topics-today) | Not imported by any rendered file |
| `src/components/Status.js` | Snackbar with the MQTT connection status | Not imported. Imports `./hooks/mqtt` (wrong path) and `MuiAlert` from `@mui/material` (doesn't exist there). **The Dashboard shows no connection status today** |
| `src/constants/index.js` | Re-exports both constants files | Not imported by anything rendered |

The other branches (`master`, `38-add-new-menu`, `49-update-pipeline-to-upload-artifacts`, `51-increase-size-switches`, `37-3d-model-version-branch`) use the same topic set or a subset. The only extra topic is `camper/sensors/temperatures/48:3f:da:c:74:fe/out`, an old placeholder on `master` before the Zigbee topics.

---

## Gaps only the live broker in Lars can answer

A `mosquitto_sub -v -t '#'` (with `-R` to separate retained from live messages) on the Pi for a few minutes, plus toggling the boiler and pump, would close most of these.

1. **Actuator echo.** Does anything publish on `camper/actuators/boiler/out` or `camper/actuators/waterpump/out`? With what payload? Retained? Does it reflect the real relay state or just acknowledge the command? Any other state topic?
2. **Actuator consumer.** What subscribes to `camper/actuators/+/in` (Node-RED? a script on the Pi?), and how does it react to the boot-time `{"state":"off"}`, to `"undefined"`, to QoS 0, and to two Dashboards (Panel plus Phone) disagreeing? Is the spare fourth relay wired to anything?
3. **Fresh water sensor alive and on this broker?** Is `camper/sensors/watertanklevels/48:3f:da:c:74:fe/out` still published, and with the committed payload? Is the flashed firmware the committed one? Its config points at `192.168.68.69:1883`, while the Dashboard uses `ws://raspberrypi4:9001`.
4. **Fresh water direction and range.** Is 100 full or empty, and are negative values ever seen?
5. **Temperature sensors.** Which device model, which actual fields, how often they report, retained or not, and is Zigbee2MQTT availability (`<friendly_name>/availability`) or `bridge/state` turned on? Those could drive "sensor offline" UX.
6. **Anything else already on the broker.** Topics that no repo knows about, for example a battery monitor, solar controller, shore-power or gas sensor added outside Git, or Zigbee2MQTT `bridge/*` topics.
7. **Broker setup.** Listeners (1883 TCP, 9001 WebSockets), whether anonymous access is allowed, persistence (whether retained values survive a reboot), and whether Phones can reach `raspberrypi4` by name.
8. **Which Dashboard build runs on the Panel.** The `dev` source (with the broken actuator constants) or an older build, such as the local `build/` from 2024-02-08.

---

## mqtt.js check

`package-lock.json` resolves `mqtt` to **5.1.3**. In that version, `MqttClient.publish(topic, message, opts, callback)` (`node_modules/mqtt/build/lib/client.js`, and the same code in the `dist/mqtt.min.js` browser bundle the Dashboard imports) does:

```js
if (typeof opts === 'function') { callback = opts; opts = null; }
opts = opts || {};
const defaultOpts = { qos: 0, retain: false, dup: false };
opts = Object.assign(Object.assign({}, defaultOpts), opts);
const { qos, retain, dup, properties, cbStorePut } = opts;
```

`Object.assign({}, defaultOpts, 2)` copies nothing from a number. So the Dashboard's `client.publish(topic, msg, 2)` goes out as **QoS 0, retain false**. The intended call would be `client.publish(topic, msg, { qos: 2 })`.
