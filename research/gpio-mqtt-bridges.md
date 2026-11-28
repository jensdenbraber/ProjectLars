# Existing GPIO-to-MQTT bridges for a Raspberry Pi

Research for [Existing GPIO-to-MQTT bridges for a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/issues/95), on the map [Settings screen and pin service spec](https://github.com/jensdenbraber/ProjectLars/issues/93).

**Checked:** 2026-11-28. Versions, dates and line numbers are as of that day. Source links point at fixed tags or commits so they stay valid.

**Method:** I read the projects' own repositories (source at the released tag or a fixed commit), release pages, package registries (PyPI, npm) and official docs. Behaviour described below comes from **reading the source, not from running it on a Pi**. Anything I could not confirm is marked _unconfirmed_ and collected under [Open gaps](#open-gaps).

## The question

Is there a maintained open-source program that already bridges the Pi's GPIO to MQTT, so that the pin service could be reused instead of built? For each serious candidate the ticket asks for:

1. maintenance status, Raspberry Pi 4 on Raspberry Pi OS Bookworm, and which GPIO interface it uses;
2. how the Pin configuration is defined (a static file, or changeable at runtime) and whether a change needs a restart;
3. MQTT topics and payloads for switching an output and reporting its state: retained state, availability / last will, time of the last change;
4. what it does with outputs at start, on a configuration change, and when it stops;
5. footprint and dependencies on a Pi 4 that already runs Mosquitto and, by every sign, Zigbee2MQTT.

What the pin service has to meet, from the ticket:

- The Dashboard commands the boiler on `camper/actuators/boiler/in` with `{"state": "off" | "50_degrees" | "70_degrees"}`, and the water pump on `camper/actuators/waterpump/in` with `{"id": <epoch ms>, "state": "on" | "off"}`.
- [How controls and the connection show real state](https://github.com/jensdenbraber/ProjectLars/issues/71) wants each Appliance's state reported back, retained, and re-reported about once a minute.
- [Warnings and thresholds](https://github.com/jensdenbraber/ProjectLars/issues/74) wants the time the state last changed.
- The pin mapping must be editable from the Panel in Settings.

## Answer in brief

- **None of the candidates lets the pin mapping change while it runs.** Every one reads a fixed configuration at start: a YAML file, or a Node-RED flow. To change a Pin you rewrite that configuration and restart the program (or redeploy the flow), and the restart affects the outputs. Settings would need something else that owns the mapping and drives that rewrite and restart.
- **None publishes the time an output last changed.**
- **mqtt-io** (formerly pi-mqtt-gpio) is the only maintained, purpose-built bridge among them. It has a proper availability topic (`running` / `stopped` / `dead`, with a Last Will) and retained output state, opt-in. It publishes output state only at start and on change, never periodically. Its topics have a fixed shape (`<prefix>/output/<name>/set`) and payloads must match exactly, so the Dashboard's current JSON commands would not work unchanged. Releases are slow (2.6.0 in October 2024, then 2.7.0 in October 2026), and of its three Pi GPIO back-ends one is broken on a fresh install.
- **Node-RED** is not a bridge but a general runtime. With it, the pin service would be *built* as a flow. Anything is possible there, including today's topics, retained state with a time, a periodic re-report and a last will, but you write all of it. In its GPIO nodes, each node's Pin is fixed in the flow.
- **LNXlink** (a Linux-to-MQTT agent with a GPIO add-on) re-reports state every few seconds and has a last will. But its relay handling is weak: "off" turns the Pin into an input, there is no start state and no inversion.
- **rpi5-gpio-mqtt** is a small hobby project (about 200 lines). It shows how little code the basic job takes, but it has no availability topic and no stated licence file.

## Comparison

| | [mqtt-io](#mqtt-io) | [Node-RED + Pi GPIO nodes](#node-red-with-the-pi-gpio-nodes) | [LNXlink gpio add-on](#lnxlink-gpio-add-on) | [rpi5-gpio-mqtt](#rpi5-gpio-mqtt) |
|---|---|---|---|---|
| **Latest release** | 2.7.0, 2026-10-18 (before that 2.6.0, 2024-10-17) | Node-RED 5.0.10, 2026-11-17. `node-red-node-pi-gpio` 2.0.7, 2026-02-27 (before that 2.0.6, 2023-03-15). `node-red-node-pi-gpiod` 0.5.1, 2025-12-12 | 2026.10.0, 2026-10-17, monthly releases | No releases. Last commit 2026-01-25 |
| **Activity** | 508 stars, 64 open issues, commits in 2026 | Node-RED very active. The GPIO node changed once since 2023 | 498 stars, active. `gpio.py` last changed 2026-07-14 | 2 stars, one author |
| **GPIO interface** | Per module: `raspberrypi` (RPi.GPIO), `gpiozero`, `gpiod` (broken with the current `gpiod` package, fix in an open PR) | `pi-gpio`: a Python helper using RPi.GPIO. `pi-gpiod`: the pigpiod daemon | RPi.GPIO | libgpiod v2 Python bindings |
| **Pi 4 + Bookworm** | Needs Python ≥ 3.9 (Bookworm ships 3.11.2). Docs say nothing about Bookworm. RPi.GPIO fails on a Pi 5 | Node-RED 5 needs Node.js ≥ 22.9 (Bookworm ships 18.20.4; the installer adds Node 22). GPIO on Bookworm is not documented | Not documented | Written for Pi 5 on Bookworm. The apt install in its README gives libgpiod **v1** bindings on Debian Bookworm, but the code uses v2 (_inferred, unconfirmed_) |
| **Pin configuration** | YAML file named on the command line, read once at start | A property of each GPIO node in the flow | YAML (`settings.gpio.outputs`), read at start | `config.yaml`, read at start |
| **Change at runtime?** | No. Rewrite the file and restart. SIGHUP stops it, it does not reload | Only by redeploying the flow (editor or Admin API), which restarts nodes | No | No |
| **Command topic / payload** | `<prefix>/output/<name>/set`, payload exactly `on_payload` / `off_payload` (default `ON` / `OFF`). Also `…/set_on_ms`, `…/set_off_ms` | Whatever the flow subscribes to, so today's topics could stay | `<prefix>/<clientId>/commands/gpio/gpio_<name>`, `on` / `off` | `<prefix>/output/<id>/set`, `ON` / `OFF` |
| **State topic** | `<prefix>/output/<name>`, `ON` / `OFF`. Retained only with `retain: yes` (default no) | Whatever the flow publishes. The MQTT-out node has a retain flag | `<prefix>/<clientId>/monitor_controls/gpio`, JSON `{"output_<name>": "ON"}`, retained | `<prefix>/output/<id>/state`, retained |
| **When state is published** | At start and on each change. Not periodically, not after a reconnect | As the flow decides | Every `update_interval` (default 5 s). With `update_on_change`: on change, plus all values every 900 s | Only after a command |
| **Availability / last will** | `<prefix>/status`: `running` (on connect and every `keepalive` s, default 10), `stopped` (clean exit), `dead` (Last Will). All retained | Broker config node supports birth, close and will messages | `<prefix>/<clientId>/lwt` `ON` / `OFF`, retained, used as Last Will | None |
| **Time of last change** | No | Only if the flow adds it | No | No |
| **Outputs at start** | `initial: high \| low` applied at setup. Without it, the current level is read and published | "Initialise pin state?" level if ticked, otherwise nothing is written | No start-state option. Reported `ON` only if the Pin is already an output | `initial` on/off, honours `inverted` |
| **Outputs at stop** | `raspberrypi` module: `GPIO.cleanup()`, so used Pins go back to inputs with no pull | Helper is told to `close` (which runs `GPIO.cleanup(pin)`) and is SIGKILLed right after. Whether cleanup runs first is _unconfirmed_ | No cleanup | Process exits and the lines are released. State afterwards not guaranteed |
| **Footprint** | Python venv, 8 direct dependencies plus the GPIO library. Installs module dependencies with pip at start by default | Node.js ≥ 22.9, Node-RED and its web editor. One Python process per GPIO node | A whole Linux monitoring agent. GPIO is one add-on among many | Python, paho-mqtt, gpiod, PyYAML, python-dotenv |
| **Licence** | MIT | Apache-2.0 | MIT | README says MIT, but the repo has no licence file |

## mqtt-io

[flyte/mqtt-io](https://github.com/flyte/mqtt-io), renamed from pi-mqtt-gpio. It "Exposes general purpose inputs and outputs (GPIO), hardware sensors and serial devices to an MQTT server" ([README](https://github.com/flyte/mqtt-io/blob/2.7.0/README.md)).

### Maintenance

- **Releases:** 2.7.0 on 2026-10-18, 2.6.0 on 2024-10-17, and 2.5.x / 2.4.x in mid-2024 ([releases](https://github.com/flyte/mqtt-io/releases)). PyPI has the same: `mqtt-io` 2.7.0, `requires_python >=3.9,<4.0` ([PyPI](https://pypi.org/project/mqtt-io/), [pyproject.toml](https://github.com/flyte/mqtt-io/blob/2.7.0/pyproject.toml#L10-L11)).
- **What 2.7.0 contains:** a gpiozero output fix, dropping Python 3.8, a stream reconnect fix, and replacing `pkg_resources` ([2.7.0 notes](https://github.com/flyte/mqtt-io/releases/tag/2.7.0)).
- **Activity:** 508 stars and 64 open issues. The last commit was 2026-10-18, and there were commits in March, July and October 2026 (checked through `gh api repos/flyte/mqtt-io`).
- **Pi GPIO modules** ([README, GPIO modules](https://github.com/flyte/mqtt-io/blob/2.7.0/README.md)):
  - `raspberrypi` uses **RPi.GPIO** ([`REQUIREMENTS = ("RPi.GPIO",)`](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/modules/gpio/raspberrypi.py#L13)). RPi.GPIO's last release is 0.7.1 of 2022-02-06. Pi 4 support was added in 0.7.0 (2019) ([PyPI RPi.GPIO](https://pypi.org/project/RPi.GPIO/)). Its wheels are only for `linux armv6l` and CPython up to 3.10, so on Bookworm's Python 3.11 pip builds it from source. On a Pi 5 it fails with "Cannot determine SOC peripheral base address" ([issue #340](https://github.com/flyte/mqtt-io/issues/340)).
  - `gpiozero` uses GPIO Zero ([source](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/modules/gpio/gpiozero.py#L22)). Outputs crashed with a KeyError until 2.7.0 ([issue #414](https://github.com/flyte/mqtt-io/issues/414), [fix #415](https://github.com/flyte/mqtt-io/pull/415)).
  - `gpiod` uses libgpiod, but it **doesn't work on a fresh install**. It "was written for an old, unmaintained package that used to be called gpiod. That name now belongs to the official libgpiod library … so mqtt-io crashes as soon as it tries to set up the module." That quote is from the still-open [PR #448](https://github.com/flyte/mqtt-io/pull/448) (2026-11-04), which adds a `gpiod2` module. The workaround is `pip install "gpiod<2.0.0"` ([issue #350](https://github.com/flyte/mqtt-io/issues/350)).
- **Bookworm:** nothing in the mqtt-io docs mentions Bookworm or Raspberry Pi OS versions. Bookworm's Python 3.11.2 ([Debian](https://packages.debian.org/bookworm/python3)) satisfies `>=3.9`. Bookworm only allows `pip` inside a virtual environment ([Raspberry Pi docs](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/os/using-python.adoc#L10)). That fits mqtt-io's documented install into a venv under supervisor ([deployment/supervisor.md](https://github.com/flyte/mqtt-io/blob/2.7.0/docs_src/deployment/supervisor.md)). The Docker image is marked "experimental and unmaintained" ([deployment/docker.md](https://github.com/flyte/mqtt-io/blob/2.7.0/docs_src/deployment/docker.md)).

### Pin configuration

- "Configuration is written in a YAML file which is passed as an argument to the server on startup" ([README](https://github.com/flyte/mqtt-io/blob/2.7.0/README.md)). The entry point takes one positional `config` argument, loads and validates it once, then runs ([`__main__.py`](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/__main__.py#L62-L123)).
- An output is a `digital_outputs` entry with `name`, `module` and `pin`, plus the options `on_payload`, `off_payload`, `inverted`, `timed_set_ms`, `initial`, `publish_initial` and `retain` ([schema](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/config/config.schema.yml#L684-L851)).
- **There is no runtime change.** No MQTT topic or API changes the configuration. SIGHUP, SIGTERM and SIGINT all cancel the main task and shut the program down; none of them reloads ([server.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L1469-L1477)). A Pin change means rewriting the YAML and restarting the process.

### MQTT topics and payloads

- **Switching:** it subscribes to `<topic_prefix>/output/<name>/set`, `/set_on_ms` and `/set_off_ms` ([schema](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/config/config.schema.yml#L713-L728), [server.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L567-L585)). A `/set` payload must equal `on_payload` or `off_payload` exactly (defaults `"ON"` / `"OFF"`), otherwise it is logged and ignored ([server.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L1330-L1338)). `set_on_ms` / `set_off_ms` take a number of milliseconds, then flip back ([server.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L1114-L1151)).
- **State:** published to `<topic_prefix>/output/<name>` as `on_payload` / `off_payload`, retained only if `retain: yes` (default `no`) ([server.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L479-L511), [schema](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/config/config.schema.yml#L818-L823)).
- **When state is published:** the state event fires only once at start and then on each change ([server.py, the three call sites](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L545-L564), [L1166-L1181](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L1166-L1181)). There is no periodic re-publish of outputs, and none after an MQTT reconnect.
- **Availability:** a retained `<topic_prefix>/status` topic (name configurable) ([schema](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/config/config.schema.yml#L97-L126)):
  - `running` on connect, and again every `keepalive` seconds (default 10) ([server.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L699-L731), [L1207-L1234](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L1207-L1234));
  - `stopped` on a clean exit ([server.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L1532-L1546));
  - `dead` as the MQTT Last Will ([server.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L262-L267)).
- **Time of last change:** not published. The payload is the bare on/off string.
- **Home Assistant discovery** is optional (`mqtt.ha_discovery`) ([docs](https://github.com/flyte/mqtt-io/blob/2.7.0/docs_src/config/ha_discovery.md)).
- **Fit with today's Dashboard commands:** the topic shape is fixed, so `camper/actuators/waterpump/in` can't be used as is. The water pump payload carries a changing `id`, so it can never equal a fixed `on_payload`. Each output is a single Pin that is on or off. The boiler's three states would need two outputs (if it is wired that way, _unconfirmed_), with the translation from state to Pins done elsewhere.

### Outputs at start, on a configuration change, and at stop

- **Start:**
  - With `initial: high | low`, the level is set when the Pin is set up (for `raspberrypi`, passed to RPi.GPIO's `setup(..., initial=…)`) ([raspberrypi.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/modules/gpio/raspberrypi.py#L44-L56), [schema](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/config/config.schema.yml#L801-L817)).
  - Without `publish_initial`, mqtt-io reads the Pin's actual level after setup and publishes it ([server.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L545-L564)).
  - In the `gpiozero` module, `initial` is stored next to `kwargs` rather than in it, so it seems never to reach the GPIO Zero device ([gpiozero.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/modules/gpio/gpiozero.py#L63-L66)). _From reading the code, unconfirmed._
- **Configuration change:** only a restart is possible, so the output does the stop behaviour below followed by the start behaviour above.
- **Stop:**
  - mqtt-io publishes `stopped`, disconnects, then calls each module's `cleanup()` ([server.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/server.py#L1488-L1505)).
  - For `raspberrypi` that is `GPIO.cleanup()` ([raspberrypi.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/modules/gpio/raspberrypi.py#L93-L94)). RPi.GPIO documents this as "returning all channels you have used back to inputs with no pull up/down" ([RPi.GPIO wiki](https://sourceforge.net/p/raspberry-gpio-python/wiki/BasicUsage/)). What a relay does with a floating input depends on the relay board.
  - The `gpiod` module's cleanup only stops its interrupt threads ([gpiod.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/modules/gpio/gpiod.py#L141-L144)). The lines are released when the process exits; see [Line state after a process exits](#line-state-after-a-process-exits).
- **Safety option:** `timed_set_ms` turns an output back after a set time, "so you don't have to rely on a second 'off' message getting through MQTT" ([schema](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/config/config.schema.yml#L787-L800)).

### Footprint

- One Python process. Direct dependencies: PyYAML, Cerberus, typing-extensions, aiomqtt, backoff, confp, packaging, docutils ([pyproject.toml](https://github.com/flyte/mqtt-io/blob/2.7.0/pyproject.toml#L10-L21)), plus the GPIO module's own library.
- By default (`options.install_requirements: yes`) it **runs `pip install` at start** for missing module libraries ([schema](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/config/config.schema.yml#L1028-L1043), [modules/\_\_init\_\_.py](https://github.com/flyte/mqtt-io/blob/2.7.0/mqtt_io/modules/__init__.py#L20-L24)). In a camper without internet those libraries would have to be preinstalled and the option turned off.
- RAM and CPU use: _not measured._

## Node-RED with the Pi GPIO nodes

[Node-RED](https://github.com/node-red/node-red) is "Low-code programming for event-driven applications". Its Pi GPIO nodes live in [node-red-nodes](https://github.com/node-red/node-red-nodes).

### Maintenance

- **Node-RED** 5.0.10 and 4.1.18 were both released 2026-11-17 ([releases](https://github.com/node-red/node-red/releases)). Node-RED 5 "now requires Node.js 22.9 or later" ([5.0.0 notes](https://github.com/node-red/node-red/releases/tag/5.0.0), [package.json engines](https://github.com/node-red/node-red/blob/5.0.10/package.json#L133-L135)).
  - Debian Bookworm ships Node.js 18.20.4 ([Debian](https://packages.debian.org/bookworm/nodejs)).
  - The official Pi install script installs "the Node.js v22 LTS release" from NodeSource if Node is missing ([Running on Raspberry Pi](https://nodered.org/docs/getting-started/raspberrypi)).
- **`node-red-node-pi-gpio`** 2.0.7 was released 2026-02-27; before that 2.0.6 on 2023-03-15 ([npm](https://www.npmjs.com/package/node-red-node-pi-gpio), [commits](https://github.com/node-red/node-red-nodes/commits/master/hardware/PiGpio)).
  - It drives Pins "using the RPi.GPIO python library that is part of Raspbian" ([README](https://github.com/node-red/node-red-nodes/blob/595b666f2d425ccf8eaac61d837b2180adc1d7d1/hardware/PiGpio/README.md)), through a Python helper ([nrgpio.py](https://github.com/node-red/node-red-nodes/blob/595b666f2d425ccf8eaac61d837b2180adc1d7d1/hardware/PiGpio/nrgpio.py#L3)).
  - The 2.0.7 change sets `RPI_LGPIO_REVISION` for old board revision codes ([nrgpio](https://github.com/node-red/node-red-nodes/blob/595b666f2d425ccf8eaac61d837b2180adc1d7d1/hardware/PiGpio/nrgpio#L5-L8)). That variable belongs to rpi-lgpio, a drop-in for RPi.GPIO "on top of kernels that only support the gpiochip device" ([rpi-lgpio](https://rpi-lgpio.readthedocs.io/en/latest/), [differences](https://rpi-lgpio.readthedocs.io/en/latest/differences.html)).
- **`node-red-node-pi-gpiod`** 0.5.1 was released 2025-12-12 ([npm](https://www.npmjs.com/package/node-red-node-pi-gpiod)). It talks to the pigpiod daemon, which "must be running on the pi" and by default listens on TCP port 8888, "obviously a security vulnerability" ([README](https://github.com/node-red/node-red-nodes/blob/595b666f2d425ccf8eaac61d837b2180adc1d7d1/hardware/pigpiod/README.md)).
- **Bookworm:** Node-RED's Raspberry Pi page says nothing about GPIO libraries or Bookworm ([Running on Raspberry Pi](https://nodered.org/docs/getting-started/raspberrypi)). Community threads report needing `python3-rpi-lgpio` for the GPIO node on Bookworm. Those are not primary sources: _unconfirmed_.

### Pin configuration

- The Pin is a property of each `rpi-gpio out` node, fixed when the node is created: `this.pin = (n.bcm === true) ? n.pin : pin2bcm[n.pin]`. A message only carries the level ([36-rpi-gpio.js](https://github.com/node-red/node-red-nodes/blob/595b666f2d425ccf8eaac61d837b2180adc1d7d1/hardware/PiGpio/36-rpi-gpio.js#L136-L171)).
- To change it, redeploy the flow, from the editor or through the Admin API `POST /flows`. A `full` deploy stops all nodes; `nodes` stops only modified nodes; `flows` stops the flows that contain them ([Admin API](https://nodered.org/docs/api/admin/methods/post/flows/)).
- So a Settings-driven mapping in Node-RED is something you design and build as a flow, not something the nodes offer.

### MQTT topics and payloads

- There are no predefined topics. The flow subscribes and publishes wherever you wire it, so today's `camper/actuators/*/in` topics and JSON could stay.
- The MQTT broker configuration supports birth, close and will messages ([10-mqtt.js](https://github.com/node-red/node-red/blob/5.0.10/packages/node_modules/@node-red/nodes/core/network/10-mqtt.js#L562-L572)).
- Retained state, a time of last change and a periodic re-report are all up to the flow.
- Flow memory ("context") is "stored in memory only" by default and cleared on restart. A file store is optional and "only writes … every 30 seconds" ([context docs](https://nodered.org/docs/user-guide/context)).

### Outputs at start, on a configuration change, and at stop

- **Start (deploy):** each `rpi-gpio out` node spawns its own helper process. If "Initialise pin state?" is ticked it passes the chosen level; otherwise the Pin is made an output and no level is written ([36-rpi-gpio.js](https://github.com/node-red/node-red-nodes/blob/595b666f2d425ccf8eaac61d837b2180adc1d7d1/hardware/PiGpio/36-rpi-gpio.js#L174-L182), [nrgpio.py](https://github.com/node-red/node-red-nodes/blob/595b666f2d425ccf8eaac61d837b2180adc1d7d1/hardware/PiGpio/nrgpio.py#L68-L72), [labels](https://github.com/node-red/node-red-nodes/blob/595b666f2d425ccf8eaac61d837b2180adc1d7d1/hardware/PiGpio/locales/en-US/36-rpi-gpio.json)).
- **Stop or redeploy:** the node writes `close <pin>` to the helper, then sends it `SIGKILL` as soon as the write completes ([36-rpi-gpio.js](https://github.com/node-red/node-red-nodes/blob/595b666f2d425ccf8eaac61d837b2180adc1d7d1/hardware/PiGpio/36-rpi-gpio.js#L229-L240)). The helper's close path runs `GPIO.cleanup(pin)`, which makes the Pin an input ([nrgpio.py](https://github.com/node-red/node-red-nodes/blob/595b666f2d425ccf8eaac61d837b2180adc1d7d1/hardware/PiGpio/nrgpio.py#L73-L82)). Whether cleanup wins the race against the kill is _unconfirmed_.
- **Configuration change:** a redeploy that touches the node is a stop followed by a start.

### Footprint

- Node.js ≥ 22.9, Node-RED, and its web editor on port 1880, which has to be secured. There is one extra Python process per GPIO node.
- The docs suggest `node-red-pi --max-old-space-size=256` because of "the limited memory of the Raspberry Pi" ([Running on Raspberry Pi](https://nodered.org/docs/getting-started/raspberrypi)).
- Zigbee2MQTT itself needs Node.js `^22.2.0 || ^24 || <=26.2` ([package.json](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/package.json#L12-L14)). If Lars runs it natively rather than in Docker, a Node.js runtime is already on the Pi (_unconfirmed_ how it runs).
- RAM and CPU use: _not measured._

## LNXlink gpio add-on

[bkbilly/lnxlink](https://github.com/bkbilly/lnxlink): "Effortlessly manage your Linux machine using MQTT". It is a system-monitoring and remote-control agent, mainly for Home Assistant. GPIO is one of its add-ons.

- **Maintenance:** releases roughly monthly, the latest 2026.10.0 on 2026-10-17 ([releases](https://github.com/bkbilly/lnxlink/releases)). 498 stars. `gpio.py` last changed 2026-07-14 ([history](https://github.com/bkbilly/lnxlink/commits/master/lnxlink/modules/gpio.py)). It only runs if `/proc/device-tree/model` contains "raspberry".
- **GPIO interface:** RPi.GPIO, installed on demand ([gpio.py](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/modules/gpio.py#L110-L111)). Bookworm is not mentioned.
- **Configuration:** `settings.gpio.outputs` (name and Pin) in the LNXlink YAML, read at start ([gpio.py](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/modules/gpio.py#L103-L127)). There is no runtime change.
- **Topics:**
  - Commands arrive on `<prefix>/<clientId>/commands/gpio/gpio_<name>` with `on` / `off` ([\_\_main\_\_.py](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/__main__.py#L344), [gpio.py](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/modules/gpio.py#L179-L191)).
  - State goes to `<prefix>/<clientId>/monitor_controls/gpio` as JSON `{"output_<name>": "ON" | "OFF"}`, retained ([\_\_main\_\_.py](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/__main__.py#L186-L221)).
  - All values are re-published every `update_interval` (default 5 s). With `update_on_change`, values go out only on change, plus all of them every 900 s ([\_\_main\_\_.py](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/__main__.py#L127), [L313-L322](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/__main__.py#L313-L322), [defaults](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/consts.py#L66-L67)).
  - A retained `<prefix>/<clientId>/lwt` carries `ON` / `OFF` and doubles as the Last Will ([mqtt.py](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/mqtt.py#L95-L100)).
  - No time of last change.
- **Outputs:**
  - There is no start-state option. At start an output is reported `ON` if the Pin is already an output, otherwise `OFF` ([gpio.py](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/modules/gpio.py#L38-L43)).
  - "off" drives the Pin low and then **turns it into an input**. There is no inversion option ([gpio.py](https://github.com/bkbilly/lnxlink/blob/096d69a1d7291cf49497bb2b24591a77e274e201/lnxlink/modules/gpio.py#L71-L88)).
  - The add-on never calls `GPIO.cleanup()`.
- **Footprint:** a full monitoring agent (Python ≥ 3.8 per [PyPI](https://pypi.org/project/lnxlink/)). The other add-ons can be excluded in its configuration.

## rpi5-gpio-mqtt

[brunden-ggl/rpi5-gpio-mqtt](https://github.com/brunden-ggl/rpi5-gpio-mqtt), announced on the [Home Assistant forum](https://community.home-assistant.io/t/raspberry-pi-5-gpio-to-mqtt-the-missing-link-is-here/978597) on 2026-01-24.

- **Maintenance:** no releases. Seven commits between 2026-01-16 and 2026-01-25, 2 stars ([commits](https://github.com/brunden-ggl/rpi5-gpio-mqtt/commits/main)). The README says MIT, but the repo has no licence file ([README.EN.md](https://github.com/brunden-ggl/rpi5-gpio-mqtt/blob/a019013037c6d2528e3f1c4d9d7f513dd89cbfc8/README.EN.md)).
- **GPIO interface:** libgpiod **v2** Python API (`Chip`, `LineSettings`, `request_lines`) ([runtime.py](https://github.com/brunden-ggl/rpi5-gpio-mqtt/blob/a019013037c6d2528e3f1c4d9d7f513dd89cbfc8/runtime.py#L9-L10)).
  - The README installs `python3-libgpiod` with apt "on Bookworm". Debian Bookworm's package is 1.6.3, the v1 API ([Debian](https://packages.debian.org/bookworm/python3-libgpiod)).
  - So the documented install would seem not to match the code. _Inferred, not tested; Raspberry Pi's own archive not checked._
- **Configuration:** `config.yaml`, read at start ([runtime.py](https://github.com/brunden-ggl/rpi5-gpio-mqtt/blob/a019013037c6d2528e3f1c4d9d7f513dd89cbfc8/runtime.py#L16-L18)).
- **Topics:** `<MQTT_PREFIX>/output/<id>/set` with `ON` / `OFF`. State goes to `<prefix>/output/<id>/state`, retained, but **only after a command**: nothing is published at start ([runtime.py](https://github.com/brunden-ggl/rpi5-gpio-mqtt/blob/a019013037c6d2528e3f1c4d9d7f513dd89cbfc8/runtime.py#L109-L136)). No last will, no availability topic, no time of last change.
- **Outputs:** `initial` on/off with `inverted` at start ([runtime.py](https://github.com/brunden-ggl/rpi5-gpio-mqtt/blob/a019013037c6d2528e3f1c4d9d7f513dd89cbfc8/runtime.py#L33-L50)). At stop, the process exits and the lines are released (see below).

## Also seen, not examined further

- Old forks of pi-mqtt-gpio ([BitStab](https://github.com/BitStab/pi-mqtt-gpio), last push 2021; [hpeyerl](https://github.com/hpeyerl/pi-mqtt-gpio), [mrinc](https://github.com/mrinc/pi-mqtt-gpio)): superseded by mqtt-io.
- [t3hk0d3/mqtt-io](https://github.com/t3hk0d3/mqtt-io): the fork behind mqtt-io's open `gpiod2` PR.
- [graysonarts/rust-gpio-mqtt-bridge](https://github.com/graysonarts/rust-gpio-mqtt-bridge): "between GPIO input pins and MQTT messages", so inputs only, by its description.
- [MStylesMS/PxIO](https://github.com/MStylesMS/PxIO): C++, AGPL-3.0, INI configuration, part of an escape-room product family. Created 2026-07, 0 stars.
- [ashimokawa/gpio2mqtt](https://codeberg.org/ashimokawa/gpio2mqtt) (Codeberg, C, LEDs and buzzers): found by web search only, not opened.
- [akking/gpio_mqtt_rpi](https://github.com/akking/gpio_mqtt_rpi): last push 2023-03.

A GitHub repository search for "gpio mqtt" turned up nothing else maintained for Pi relay outputs.

## Cross-cutting facts

### Line state after a process exits

These facts belong mainly to [Driving relays from GPIO on Raspberry Pi OS](https://github.com/jensdenbraber/ProjectLars/issues/94); they are summarised here because every candidate hits them.

- With the gpiochip interface (libgpiod, and lgpio / rpi-lgpio, and GPIO Zero's default factory), libgpiod's own `gpioset` says: "The line output state is maintained until the process exits, but after that is not guaranteed." Also: "When a process exits, any GPIO lines it has requested are automatically released. Once released, the state of a line may be modified by the kernel or another process." ([gpioset.c, libgpiod GitHub mirror](https://github.com/brgl/libgpiod/blob/b1071a55288d595a80709204a73932eb19a0a400/tools/gpioset.c#L47-L82); kernel.org refused automated access).
- GPIO Zero: "at the end of your script, cleanup is run automatically, restoring your GPIO pins to the state they were found" ([FAQ](https://gpiozero.readthedocs.io/en/stable/faq.html)).
- RPi.GPIO's `cleanup()` returns used channels "back to inputs with no pull up/down" ([wiki](https://sourceforge.net/p/raspberry-gpio-python/wiki/BasicUsage/)).
- After power-on, "GPIO pins are generally configured as inputs" with their default pulls ([Raspberry Pi docs](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/raspberry-pi/gpio-on-raspberry-pi.adoc#L359-L361)).
- Raspberry Pi's own Python GPIO guide points only to GPIO Zero ([using-gpio.adoc](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/os/using-gpio.adoc)).

So for every candidate, a restart (which is what a mapping change needs) leaves each relay input briefly undriven or returned to an input. What the Appliance does then depends on the relay board.

## Fit against what the pin service needs

| Need | mqtt-io | Node-RED | LNXlink | rpi5-gpio-mqtt |
|---|---|---|---|---|
| Mapping editable from Settings at runtime | No. Needs another component to rewrite the YAML and restart | Only by redeploying, i.e. a flow you build | No | No |
| State retained | Yes, opt-in `retain` | Up to the flow | Yes | Yes, after the first command |
| State re-reported about once a minute | No (start and change only) | Up to the flow | Yes (every 5 s by default) | No |
| Time of last change | No | Up to the flow | No | No |
| Availability / last will | Yes: running / stopped / dead | Up to the flow (birth / close / will supported) | Yes: `lwt` ON / OFF | No |
| Today's Dashboard topics and payloads | No (fixed topic shape, exact plain payloads) | Yes, if the flow uses them | No | No |
| Defined output at start | Yes (`initial`) | Optional per node | No | Yes |
| Behaviour at stop | `GPIO.cleanup()`: Pins become inputs | `cleanup(pin)` racing a SIGKILL | Nothing | Lines released, state not guaranteed |
| Maintained | Yes, slowly; one of three Pi back-ends broken | Yes (Node-RED); GPIO node rarely touched | Yes | Single-author hobby project |

The build-or-reuse decision itself is for [The pin service: build or reuse, runtime and storage](https://github.com/jensdenbraber/ProjectLars/issues/100).

## Open gaps

- **Not run on hardware.** All behaviour above comes from reading source at the cited tag or commit.
- **RPi.GPIO on a Pi 4 with Raspberry Pi OS Bookworm:** RPi.GPIO 0.7.1 supports the Pi 4, but whether Bookworm on a Pi 4 needs the `python3-rpi-lgpio` drop-in instead is not stated by any primary source I found. Raspberry Pi's docs only recommend GPIO Zero. This is for [Driving relays from GPIO on Raspberry Pi OS](https://github.com/jensdenbraber/ProjectLars/issues/94).
- **What the relays do when a Pin is released or becomes an input** depends on Lars's relay board and wiring: [Survey what's wired to the Pi's Pins in Lars](https://github.com/jensdenbraber/ProjectLars/issues/96).
- **How the boiler's three states map to Pins** (one relay or two) is unknown; same survey.
- **Which Raspberry Pi OS release Lars runs**, and whether Zigbee2MQTT runs natively (Node.js already present) or in Docker. This affects the Node-RED footprint.
- **RAM and CPU use** of each candidate on a Pi 4: not measured.
- **mqtt-io's `gpiozero` module ignoring `initial`**, and **Node-RED's cleanup-versus-SIGKILL race**: code reading only.
- **libgpiod version in Raspberry Pi's own Bookworm archive:** not checked; only Debian's 1.6.3 was checked.
- **Search coverage:** GitHub search, the projects' repos and a web search. GitLab and Codeberg were only reached through web search.
