# Camper automation: chat log

Raspberry Pi 4 · MQTT · GPIO · boiler thermostat · dashboard · custom SD card image · Zigbee2MQTT · kiosk screen

Saved on 2026-12-03.

> **Note:** this is the conversation in order. Later answers replace parts of earlier ones:
> - the hotspot became a Wi-Fi client connection to the camper's router (section 9);
> - the read-only root became a writable root (sections 11–13);
> - `configuration.yaml` became the template `configuration.yaml.in` with predefined sensors (section 12).
>
> The current state is the structure in **section 16**, plus the fixes in **section 17** and the kiosk screen in **sections 18–20**.

## Contents

1. Which programming language for the GPIO pins?
2. One service or several?
3. A name for the service
4. Repository structure
5. Adding a dashboard
6. A custom image for the Raspberry Pi 4
7. What is "stage-camper"?
8. Contents of the hotspot, first-boot service and first-boot script files
9. Connecting to a Wi-Fi router instead of being a hotspot
10. Total structure (first version)
11. Zigbee sensors through Zigbee2MQTT
12. Predefining paired sensors
13. Writable root: final build scripts
14. Suggestions
15. secrets.example.env
16. Total structure (current)
17. Is something missing?
18. Which OS user for the dashboard on the screen?
19. What is "camper-kiosk.pam"?
20. Does every user have a PAM file?

---

## 1. Which programming language for the GPIO pins?

**Question:** Which programming language should be used to call the GPIO pins on a Raspberry Pi? This code needs to read an MQTT message, and depending on its contents a pin needs to be switched on or off.

**Use Python.** It's the standard choice on a Raspberry Pi, and both parts of your task have good libraries:

- **[gpiozero](https://gpiozero.readthedocs.io/)** for the pins. It comes preinstalled on Raspberry Pi OS and works on every model, including the Pi 5.
- **[paho-mqtt](https://pypi.org/project/paho-mqtt/)** for MQTT.

Avoid tutorials that use `RPi.GPIO`. It doesn't work on the Pi 5, while gpiozero works on all models.

### Setup on the Pi

```bash
python3 -m venv --system-site-packages ~/mqtt-gpio
~/mqtt-gpio/bin/pip install paho-mqtt
```

The `--system-site-packages` flag lets the venv use the gpiozero that's already installed. A venv is needed because recent Raspberry Pi OS versions block system-wide `pip install`.

### Example script

```python
import paho.mqtt.client as mqtt
from gpiozero import OutputDevice

BROKER = "192.168.1.10"     # your broker's address
TOPIC  = "home/relay1/set"
PIN    = 17                 # BCM number: GPIO17 = physical pin 11

output = OutputDevice(PIN, active_high=True, initial_value=False)

def on_connect(client, userdata, flags, reason_code, properties):
    print("Connected:", reason_code)
    client.subscribe(TOPIC)  # subscribing here re-subscribes after a reconnect

def on_message(client, userdata, msg):
    payload = msg.payload.decode().strip().upper()
    if payload in ("ON", "1", "TRUE"):
        output.on()
    elif payload in ("OFF", "0", "FALSE"):
        output.off()
    else:
        print(f"Ignored unknown payload on {msg.topic}: {payload!r}")

client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
client.on_connect = on_connect
client.on_message = on_message
client.connect(BROKER, 1883)
client.loop_forever()
```

Run it with `~/mqtt-gpio/bin/python script.py`, then test it from another machine with `mosquitto_pub -h 192.168.1.10 -t home/relay1/set -m ON`.

**Notes:**
- If your messages are JSON (for example `{"state": "on"}`), parse them with `json.loads(msg.payload)` and read the field you need.
- Many relay boards switch on when the pin is low. If yours does the opposite of what you expect, set `active_high=False`.
- To start the script on boot, run it as a `systemd` service.

### Other options
- **Node-RED** is a good fit if you'd rather wire this up visually than write code. It has built-in MQTT and GPIO nodes.
- **C, Go or Rust** (through libgpiod) also work, since any language can drive the pins. They only matter if you need very precise timing, and switching a pin on an MQTT message doesn't.

---

## 2. One service or several?

**Question:** Should it be one service that handles the MQTT messages and GPIO pins, or should this be split into multiple services? In this case it's a camper where appliances can be switched on/off, like the boiler, and the temperature of the boiler can be set.

**Use one service.** A single Pi in a camper with a handful of relays and one boiler doesn't need more. Give that service a clear internal structure so it's easy to extend.

### Why one service

- **MQTT already decouples things.** The broker (Mosquitto) and whatever UI you use (Home Assistant, Node-RED, an app) already run as separate services. They talk to your controller only through MQTT topics. Splitting the controller into an "MQTT service" and a "GPIO service" would just add a second messaging layer between them.
- **Only one process can own a GPIO pin.** gpiozero/lgpio claim each pin exclusively, so two services can't share pins. Every extra service would have to own its own pins, and you'd gain little from that.
- **Fewer moving parts.** In a camper you want it to just work after a power cut. One systemd unit with `Restart=always` is easy to keep running and easy to debug.

### When splitting makes sense

Split by **device**, never by layer (MQTT vs. GPIO). For example, a separate boiler service is worth it if:

- the boiler ends up on its own hardware (an ESP32 next to the boiler, a second Pi), or
- one part is unstable or written in another language, and you don't want it taking the lights down with it.

Because everything already speaks MQTT, you can make that split later without changing the rest of the system.

### Suggested structure

```
camper-controller/
  main.py            # loads config, creates devices, starts MQTT + control loop
  mqtt_bridge.py     # maps topics to device methods, publishes state
  devices/
    switch.py        # simple on/off appliances (pump, lights, fridge)
    boiler.py        # on/off + thermostat
  config.yaml        # pins, topics, temperature limits
```

Topics, with a separate `/set` (command) and `/state` (actual state) for each:

```
camper/pump/set                 ON | OFF
camper/pump/state               ON | OFF
camper/boiler/power/set         ON | OFF
camper/boiler/setpoint/set      55
camper/boiler/setpoint/state    55
camper/boiler/temperature       48.5        (published every few seconds)
camper/controller/status        online | offline   (via MQTT Last Will)
```

### The boiler: keep the control loop independent of MQTT

This is the one design point that really matters. MQTT should only set the **setpoint and on/off**. The thermostat loop itself runs locally and keeps regulating if the broker or Wi-Fi drops.

```python
class Boiler:
    def __init__(self, relay, sensor, setpoint=55, hysteresis=2, max_temp=70):
        self.relay, self.sensor = relay, sensor
        self.enabled = False
        self.setpoint, self.hysteresis, self.max_temp = setpoint, hysteresis, max_temp

    def set_setpoint(self, value):
        self.setpoint = max(30, min(65, float(value)))   # never trust the payload

    def tick(self):
        temp = self.sensor.read()          # e.g. DS18B20; returns None on failure
        if not self.enabled or temp is None or temp >= self.max_temp:
            self.relay.off()               # fail safe: sensor error means heater off
        elif temp < self.setpoint - self.hysteresis:
            self.relay.on()
        elif temp >= self.setpoint:
            self.relay.off()
        return temp
```

In `main.py`, call `client.loop_start()` (MQTT runs in a background thread). Then run `boiler.tick()` every few seconds in the main loop and publish the temperature each time.

The rules worth following:
- **Start safe.** Every output is off when the service starts.
- **Clamp setpoints.** Never pass a received setpoint straight through.
- **Fail safe.** Turn the heater off if the sensor read fails.
- **Survive a restart.** Save the last setpoint to a local file so the boiler can resume without the broker.

**Two things to check about your boiler:**
1. **Can the Pi control its temperature directly?** The code above assumes the Pi switches the heating element with a relay and reads its own temperature sensor. Many camper boilers (Truma, Elgena) have their own controller or a fixed ECO/HOT setting. In that case the Pi only switches the boiler on/off or selects the mode, and the boiler regulates its own temperature.
2. **Is there a hardware overheat cutoff?** Software must never be the only protection against overheating. Keep the boiler's own thermal cutoff, and use a relay rated for the element's load. If it's a 230 V element, that's mains wiring.

---

## 3. A name for the service

**Question:** What would be a proper name for this service?

I'd go with **`camper-controller`**. That's also the folder name in the structure I suggested.

- **It describes what the service does.** It doesn't just pass messages between MQTT and the pins. It also runs the boiler's thermostat, so it really does control the camper.
- **It fits the topics.** It matches the `camper/...` topic prefix and the `camper/controller/status` topic already in the design.
- **It works everywhere the name shows up:**
  - systemd unit: `camper-controller.service`
  - Python package: `camper_controller`
  - MQTT client ID: `camper-controller`
  - logs: `journalctl -u camper-controller`

Names I'd avoid:
- **`mqtt-gpio-bridge`** describes the technology, not the job, and stops being accurate once it contains control logic.
- **`camper-hub`** suggests it's the central point, but that role belongs to the broker or Home Assistant.

If you split it by device later, the same pattern still works: `camper-boiler`, `camper-switches`.

---

## 4. Repository structure

**Question:** How would the repository structure look?

Here's a layout that's small but leaves room to grow. It uses a standard Python `src/` layout, keeps the hardware code separate from the logic, and keeps everything needed to deploy it in the repo.

```
camper-controller/
├── README.md
├── pyproject.toml                # dependencies + the `camper-controller` command
├── .gitignore
├── config/
│   └── config.example.yaml       # committed; the real config lives on the Pi
├── deploy/
│   ├── camper-controller.service # systemd unit
│   └── install.sh                # creates venv, user, copies unit + config
├── src/
│   └── camper_controller/
│       ├── __init__.py
│       ├── __main__.py           # allows `python -m camper_controller`
│       ├── app.py                # wiring: config → devices → MQTT → control loop
│       ├── config.py             # load + validate the YAML
│       ├── mqtt_bridge.py        # topics ↔ device methods, state publishing, Last Will
│       ├── state_store.py        # saves setpoint etc. to a local JSON file
│       ├── devices/              # logic, no hardware imports
│       │   ├── __init__.py
│       │   ├── switch.py         # on/off appliances
│       │   └── boiler.py         # thermostat
│       └── hardware/             # the only place that touches the Pi
│           ├── __init__.py
│           ├── relay.py          # wraps gpiozero OutputDevice
│           └── ds18b20.py        # reads the 1-Wire temperature sensor
└── tests/
    ├── conftest.py               # fake relay + fake sensor
    ├── test_boiler.py            # thermostat, clamping, sensor failure → off
    ├── test_switch.py
    └── test_mqtt_bridge.py       # payload parsing, topic routing
```

### Why it's split this way

**`devices/` vs `hardware/`** is the most useful split. `Boiler` takes a relay and a sensor as parameters instead of creating them itself. In tests you pass in fakes, so you can test the thermostat logic on your laptop without a Pi. That matters most for the safety rules: sensor failure turns the heater off, the maximum temperature cuts it off, and setpoints are clamped.

```python
# tests/test_boiler.py
def test_sensor_failure_turns_heater_off(fake_relay, fake_sensor):
    boiler = Boiler(fake_relay, fake_sensor, setpoint=55)
    boiler.enabled = True
    fake_sensor.value = 40
    boiler.tick()
    assert fake_relay.is_on

    fake_sensor.value = None        # sensor disconnected
    boiler.tick()
    assert not fake_relay.is_on
```

**Config is driven by data.** Adding an appliance is one line in the config, with no code change:

```yaml
# config/config.example.yaml
mqtt:
  host: localhost
  port: 1883
  username: camper
  password: change-me
  base_topic: camper

switches:
  pump:   { pin: 17, active_high: false }
  lights: { pin: 27, active_high: false }

boiler:
  relay_pin: 22
  sensor_id: 28-0123456789ab
  setpoint: 55
  min_setpoint: 30
  max_setpoint: 65
  hysteresis: 2
  max_temp: 70
```

The real config with the broker password lives at `/etc/camper-controller/config.yaml` on the Pi and stays out of git. Add `config.yaml` to `.gitignore`.

### pyproject.toml

```toml
[project]
name = "camper-controller"
version = "0.1.0"
requires-python = ">=3.11"
dependencies = ["paho-mqtt>=2.0", "gpiozero>=2.0", "pyyaml>=6.0"]

[project.optional-dependencies]
dev = ["pytest"]

[project.scripts]
camper-controller = "camper_controller.app:main"

[build-system]
requires = ["setuptools>=68"]
build-backend = "setuptools.build_meta"
```

### deploy/camper-controller.service

```ini
[Unit]
Description=Camper controller (MQTT <-> GPIO)
After=network-online.target
Wants=network-online.target

[Service]
User=camper
SupplementaryGroups=gpio
ExecStart=/opt/camper-controller/venv/bin/camper-controller --config /etc/camper-controller/config.yaml
Restart=always
RestartSec=5
StateDirectory=camper-controller

[Install]
WantedBy=multi-user.target
```

`StateDirectory=` makes systemd create `/var/lib/camper-controller/`, which is where `state_store.py` saves the last setpoint. The `gpio` group gives the service access to the pins without running as root.

One thing to get right in `app.py`: use `client.connect_async()` together with `loop_start()`, not `connect()`. If the broker isn't up yet at boot, `connect()` raises an error and the service keeps crashing and restarting. While that happens, the boiler loop isn't running. With `connect_async()` the thermostat starts right away and MQTT connects whenever the broker becomes available.

---

## 5. Adding a dashboard

**Question:** Include a dashboard in the repo/project structure.

I'd put the dashboard in the same repo as a **static web app that talks MQTT directly to the broker over WebSockets**, so there's no web backend to build. The dashboard is just another MQTT client, like the controller. The controller needs only one small change (publishing its state as retained messages, covered below), and the two parts share nothing except the topic list.

```
camper-automation/                    # repo now holds more than the service
├── README.md
├── docs/
│   └── mqtt-topics.md                # the contract between controller and dashboard
├── controller/                       # the Python service from before, moved one level down
│   ├── pyproject.toml
│   ├── src/camper_controller/
│   │   ├── app.py, config.py, mqtt_bridge.py, state_store.py
│   │   ├── devices/   (switch.py, boiler.py)
│   │   └── hardware/  (relay.py, ds18b20.py)
│   └── tests/
├── dashboard/                        # static files, no build step
│   ├── index.html
│   ├── app.js
│   ├── style.css
│   ├── config.example.js             # MQTT username/password; real config.js is gitignored
│   ├── manifest.webmanifest          # "Add to home screen" on your phone
│   └── vendor/
│       └── mqtt.min.js               # committed, not loaded from a CDN
├── config/
│   ├── controller.example.yaml
│   └── mosquitto/
│       ├── camper.conf               # MQTT + WebSocket listeners
│       └── acl                       # who may publish/subscribe to what
└── deploy/
    ├── camper-controller.service
    ├── nginx-camper.conf             # serves dashboard + proxies /mqtt to Mosquitto
    └── install.sh
```

The repo now holds the controller, the dashboard and the broker config, so I'd give it a broader name like `camper-automation`. The service itself stays `camper-controller`.

### How the parts connect

```
phone/laptop ──http──► nginx :80 ─┬─ /      → dashboard/ (static files)
                                  └─ /mqtt  → Mosquitto :9001 (WebSockets)
                                                  ▲
camper-controller ──── MQTT :1883 (localhost) ────┘
```

nginx serves both the dashboard and the MQTT connection on one port. That means the dashboard can connect to `ws://${location.host}/mqtt` without a hardcoded IP address, and Mosquitto never has to be reachable from outside the Pi.

```nginx
# deploy/nginx-camper.conf
server {
    listen 80;
    root /opt/camper-automation/dashboard;
    index index.html;

    location /mqtt {
        proxy_pass http://127.0.0.1:9001;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
```

```conf
# config/mosquitto/camper.conf
listener 1883 127.0.0.1
listener 9001 127.0.0.1
protocol websockets
allow_anonymous false
password_file /etc/mosquitto/passwd
acl_file /etc/mosquitto/acl
```

### The dashboard may only send commands

The dashboard's MQTT password is readable in the browser, so the ACL limits what that user can do. It can read everything, but it can only publish to `/set` topics. It can't fake a state or a temperature reading.

```
# config/mosquitto/acl
user controller
topic readwrite camper/#

user dashboard
topic read  camper/#
topic write camper/+/set
topic write camper/+/+/set
```

### Dashboard code stays small

With no build step, you edit a file, copy it to the Pi, and refresh the page. Each element declares which topic it sends to and which topic it shows:

```html
<label>Pump <input type="checkbox" data-set="camper/pump/set" data-state="camper/pump/state"></label>
<label>Boiler setpoint <input type="number" min="30" max="65" data-set="camper/boiler/setpoint/set" data-state="camper/boiler/setpoint/state"></label>
<p>Water: <span data-state="camper/boiler/temperature"></span> °C</p>
<div id="offline" hidden>Controller offline</div>
```

```js
// dashboard/app.js
const client = mqtt.connect(`ws://${location.host}/mqtt`, CONFIG);

client.on("connect", () => client.subscribe("camper/#"));

client.on("message", (topic, payload) => {
  const value = payload.toString();
  if (topic === "camper/controller/status") {
    document.getElementById("offline").hidden = value === "online";
  }
  document.querySelectorAll(`[data-state="${topic}"]`).forEach(el => {
    if (el.type === "checkbox") el.checked = value === "ON";
    else if ("value" in el) el.value = value;
    else el.textContent = value;
  });
});

document.querySelectorAll("[data-set]").forEach(el =>
  el.addEventListener("change", () =>
    client.publish(el.dataset.set,
      el.type === "checkbox" ? (el.checked ? "ON" : "OFF") : el.value)));
```

### Points that keep it reliable

- **The controller publishes all `/state` topics and its Last Will with `retain=True`.** A dashboard that opens or reconnects then gets the current state immediately instead of showing blanks. This is the one change needed in the controller.
- **The dashboard shows `/state`, not what you clicked.** A toggle only switches once the controller confirms it. If the controller is down, the UI won't pretend the pump is on, and the offline banner from the Last Will appears.
- **`mqtt.min.js` lives in `vendor/`, not on a CDN.** A camper is often without internet, and the dashboard has to keep working then.
- **`docs/mqtt-topics.md` is the only coupling between the two parts.** If you change a topic, update that file, `mqtt_bridge.py` and `index.html` together.
- **Don't expose port 80 to the internet.** For remote access from home, use a VPN such as Tailscale or WireGuard instead of port forwarding.

If you'd rather not build a UI yourself, Home Assistant can connect to the same broker and give you a dashboard. The controller would only need to publish MQTT discovery messages. For a handful of switches and one boiler, though, the static dashboard is less to run and maintain on the Pi.

---

## 6. A custom image for the Raspberry Pi 4

**Question:** I want to create a custom image for the Raspberry Pi 4, so everything is already installed and it's only a matter of inserting the SD card.

Use **pi-gen**, the tool Raspberry Pi OS itself is built with. You add your own build stage to the repo. A script then builds Raspberry Pi OS Lite (64-bit), installs Mosquitto, nginx, the controller and the dashboard, and writes out an `.img.xz` you flash with Raspberry Pi Imager.

You could also set up one Pi by hand and copy its SD card. I wouldn't: you can't rebuild that image reliably, you can't see what's on it, and every copy shares the same SSH keys and passwords.

### Addition to the repo

```
camper-automation/
├── .gitattributes                    # forces LF line endings (important on Windows)
├── controller/  dashboard/  config/  deploy/  docs/   (as before)
└── image/
    ├── build.sh                      # clones pi-gen, copies stage + app in, builds
    ├── config                        # pi-gen settings: hostname, user, locale, Wi-Fi country
    ├── secrets.example.env           # real secrets.env is gitignored
    └── stage-camper/
        ├── prerun.sh
        ├── EXPORT_IMAGE              # "export an image after this stage"
        ├── 00-app/
        │   ├── 00-packages           # apt packages
        │   ├── 01-run.sh             # copies app + configs into the image
        │   └── 02-run-chroot.sh      # venv, service user, enables services
        └── 01-system/
            ├── 01-run.sh             # hotspot, 1-Wire, watchdog, first-boot service
            └── files/
                ├── camper-hotspot.nmconnection.in
                ├── camper-firstboot.service
                └── camper-firstboot.sh
```

`deploy/install.sh` is no longer needed because the image stage does its job. The stage copies `deploy/camper-controller.service`, `deploy/nginx-camper.conf` and the files in `config/`, so each file still exists in only one place.

Add to `.gitignore`: `image/work/`, `image/secrets.env`.

### Build

```bash
# image/build.sh
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

PI_GEN_TAG="<newest *-arm64 tag from github.com/RPi-Distro/pi-gen/tags>"
WORK=work/pi-gen

set -a; source secrets.env; set +a

docker rm -v pigen_work 2>/dev/null || true        # leftover from a failed build
rm -rf "$WORK"
git clone --depth 1 --branch "$PI_GEN_TAG" https://github.com/RPi-Distro/pi-gen.git "$WORK"

touch "$WORK/stage2/SKIP_IMAGES"                    # don't export plain Lite, only ours
cp -r stage-camper "$WORK/"
mkdir -p "$WORK/stage-camper/00-app/files"
cp -r ../controller ../dashboard ../config ../deploy "$WORK/stage-camper/00-app/files/"
envsubst < stage-camper/01-system/files/camper-hotspot.nmconnection.in \
       > "$WORK/stage-camper/01-system/files/camper-hotspot.nmconnection"
cat config secrets.env > "$WORK/config"

(cd "$WORK" && ./build-docker.sh)
# result: image/work/pi-gen/deploy/*-camper.img.xz
```

```bash
# image/config
IMG_NAME=camper
TARGET_HOSTNAME=camper
FIRST_USER_NAME=camper-admin          # your SSH login, separate from the service user
DISABLE_FIRST_BOOT_USER_RENAME=1      # no setup wizard
ENABLE_SSH=1
PUBKEY_ONLY_SSH=1
LOCALE_DEFAULT=en_GB.UTF-8
TIMEZONE_DEFAULT=Europe/Amsterdam
WPA_COUNTRY=NL                        # Wi-Fi stays blocked until a country is set
STAGE_LIST="stage0 stage1 stage2 stage-camper"
DEPLOY_COMPRESSION=xz
```

```bash
# image/secrets.example.env
FIRST_USER_PASS=change-me
PUBKEY_SSH_FIRST_USER="ssh-ed25519 AAAA... you@laptop"
HOTSPOT_SSID=Camper
HOTSPOT_PSK=at-least-8-characters
```

pi-gen won't run natively on Windows. Build from **WSL2 (Ubuntu) with Docker** after `sudo apt install qemu-user-static binfmt-support`, or on a Linux CI runner. Because the build emulates ARM, expect 30–60 minutes.

### The stage

```bash
# stage-camper/prerun.sh
#!/bin/bash -e
if [ ! -d "${ROOTFS_DIR}" ]; then copy_previous; fi
```

```bash
# stage-camper/EXPORT_IMAGE
IMG_SUFFIX="-camper"
```

```
# stage-camper/00-app/00-packages
mosquitto
mosquitto-clients
nginx
python3-venv
python3-gpiozero
python3-lgpio
dnsmasq-base
```

```bash
# stage-camper/00-app/01-run.sh   (runs on the build host, writes into the image)
#!/bin/bash -e
APP="${ROOTFS_DIR}/opt/camper-automation"
install -d "$APP"
cp -r files/controller files/dashboard "$APP/"
install -m 644 files/deploy/camper-controller.service "${ROOTFS_DIR}/etc/systemd/system/"
install -m 644 files/deploy/nginx-camper.conf         "${ROOTFS_DIR}/etc/nginx/sites-available/camper"
install -m 644 files/config/mosquitto/camper.conf     "${ROOTFS_DIR}/etc/mosquitto/conf.d/"
install -m 644 files/config/mosquitto/acl             "${ROOTFS_DIR}/etc/mosquitto/acl"
install -D -m 640 files/config/controller.example.yaml "${ROOTFS_DIR}/etc/camper-controller/config.yaml"
```

```bash
# stage-camper/00-app/02-run-chroot.sh   (runs inside the image)
#!/bin/bash -e
APP=/opt/camper-automation

useradd --system --no-create-home --shell /usr/sbin/nologin --groups gpio camper
chgrp camper /etc/camper-controller/config.yaml

python3 -m venv --system-site-packages "$APP/venv"
"$APP/venv/bin/pip" install "$APP/controller"

rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/camper /etc/nginx/sites-enabled/camper
systemctl enable mosquitto nginx camper-controller
```

```bash
# stage-camper/01-system/01-run.sh
#!/bin/bash -e
install -m 600 files/camper-hotspot.nmconnection "${ROOTFS_DIR}/etc/NetworkManager/system-connections/"
install -m 644 files/camper-firstboot.service    "${ROOTFS_DIR}/etc/systemd/system/"
install -m 755 files/camper-firstboot.sh         "${ROOTFS_DIR}/usr/local/sbin/"
ln -sf /etc/systemd/system/camper-firstboot.service \
       "${ROOTFS_DIR}/etc/systemd/system/multi-user.target.wants/camper-firstboot.service"

# 1-Wire temperature sensor on GPIO4 (so don't use GPIO4 for a relay)
echo "dtoverlay=w1-gpio,gpiopin=4" >> "${ROOTFS_DIR}/boot/firmware/config.txt"

# hardware watchdog: reboot if the Pi hangs
install -d "${ROOTFS_DIR}/etc/systemd/system.conf.d"
printf '[Manager]\nRuntimeWatchdogSec=15\n' > "${ROOTFS_DIR}/etc/systemd/system.conf.d/watchdog.conf"
```

### Things specific to a camper

**1. The Pi creates its own Wi-Fi network.** A camper usually has no router, so the Pi runs a hotspot. You join it with your phone and open `http://10.42.0.1`, or `http://camper.local` on most devices. *(Replaced in section 9: the Pi connects to the camper's router.)*

```ini
# stage-camper/01-system/files/camper-hotspot.nmconnection.in
[connection]
id=camper-hotspot
type=wifi
autoconnect=true

[wifi]
mode=ap
ssid=${HOTSPOT_SSID}
band=bg

[wifi-security]
key-mgmt=wpa-psk
proto=rsn
pairwise=ccmp
group=ccmp
psk=${HOTSPOT_PSK}

[ipv4]
method=shared
address1=10.42.0.1/24

[ipv6]
method=ignore
```

If your camper has a 4G router, replace this file with a normal Wi-Fi client connection to that router.

**2. No MQTT passwords in the image or in git.** On first boot, a script generates them, writes them into the controller config and the dashboard's `config.js`, and never runs again.

```ini
# stage-camper/01-system/files/camper-firstboot.service
[Unit]
Description=Camper first boot setup
ConditionPathExists=!/etc/mosquitto/passwd
Before=mosquitto.service camper-controller.service nginx.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/camper-firstboot.sh

[Install]
WantedBy=multi-user.target
```

```bash
# stage-camper/01-system/files/camper-firstboot.sh
#!/bin/bash -e
gen() { tr -dc 'A-Za-z0-9' </dev/urandom | head -c 24; }
CTRL_PW=$(gen); DASH_PW=$(gen)

mosquitto_passwd -c -b /etc/mosquitto/passwd controller "$CTRL_PW"
mosquitto_passwd    -b /etc/mosquitto/passwd dashboard  "$DASH_PW"
chown mosquitto:mosquitto /etc/mosquitto/passwd && chmod 600 /etc/mosquitto/passwd

sed -i "s/^\(\s*password:\).*/\1 $CTRL_PW/" /etc/camper-controller/config.yaml
printf 'const CONFIG = { username: "dashboard", password: "%s" };\n' "$DASH_PW" \
  > /opt/camper-automation/dashboard/config.js

raspi-config nonint do_overlayfs 0     # read-only root from now on (see below)
systemctl --no-block reboot
```

**3. A read-only root filesystem.** In a camper the power often gets cut without a shutdown, and that's how SD cards get corrupted. With the overlay file system turned on (last step of the first-boot script), all writes go to RAM and the card itself is never written to. *(Dropped later in favour of a writable root, sections 11–13.)*

The trade-offs:
- After a power cut, the boiler setpoint goes back to the default from the config.
- To change anything over SSH, first run `sudo raspi-config nonint do_overlayfs 1` and reboot.

**4. Watchdog.** If the Pi hangs while the boiler relay is on, the heater would stay on. The watchdog reboots the Pi, and during a reboot the GPIO pins become inputs. Check that your relay board is **off** in that state. This doesn't replace the boiler's own thermal cutoff.

### Watch out on Windows

Bash scripts with Windows (CRLF) line endings fail inside the image with confusing errors, and pi-gen only runs `*-run.sh` files that are marked executable.

```
# .gitattributes
* text=auto eol=lf
```

Mark the scripts as executable once in git:

```bash
git update-index --chmod=+x image/build.sh image/stage-camper/prerun.sh image/stage-camper/*/*.sh image/stage-camper/01-system/files/camper-firstboot.sh
```

### Flashing and updating

- **Flash:** Raspberry Pi Imager → *Choose OS* → *Use custom* → pick the `.img.xz`. When Imager offers OS customisation, choose **No**, or it will overwrite your hostname, user and Wi-Fi settings.
- **First boot:** takes a few minutes and reboots twice (partition resize, then the first-boot script). After that the "Camper" Wi-Fi network appears.
- **Update:** build a new image and flash it to a second card. Keep the old card in the camper so you can swap back if something goes wrong.

---

## 7. What is "stage-camper"?

`stage-camper` is the custom **build stage** you add to pi-gen. It's the folder holding every step that turns plain Raspberry Pi OS Lite into your camper image.

### How pi-gen builds an image

pi-gen builds the operating system in **stages**. Each stage takes the filesystem left by the previous one and adds to it:

```
stage0  ──►  stage1  ──►  stage2  ──►  stage-camper  ──►  camper.img.xz
minimal      bootable     Raspberry    + Mosquitto, nginx,
Debian       (kernel,     Pi OS Lite   controller, dashboard,
             firmware)                 hotspot, first-boot script
```

- **stage0–stage2** come with pi-gen and produce Raspberry Pi OS Lite.
- pi-gen also has stage3–5, which add a desktop. You leave those out.
- **stage-camper** is yours and runs after stage2.

The `STAGE_LIST` line in `image/config` sets which stages run and in which order:

```bash
STAGE_LIST="stage0 stage1 stage2 stage-camper"
```

If you know Docker, the analogy is close. stage0–2 act as `FROM raspios-lite`, and stage-camper holds your own `RUN` and `COPY` steps on top.

### What's inside a stage

| File / folder | What it does |
|---|---|
| `prerun.sh` | Starts the stage from a copy of the previous stage's filesystem (`copy_previous`) |
| `00-app/`, `01-system/` | Steps, run in alphabetical order |
| `NN-packages` | List of apt packages to install |
| `NN-run.sh` | Script that runs on the **build machine** and writes into the image through `${ROOTFS_DIR}` (copying files in) |
| `NN-run-chroot.sh` | Script that runs **inside** the image, as if on the Pi itself (`useradd`, `pip install`, `systemctl enable`) |
| `files/` | Files that the scripts copy into the image |
| `EXPORT_IMAGE` | Tells pi-gen to write an `.img` after this stage |

Within each step, the numbers set the order. In `00-app` that means the packages get installed first, then `01-run.sh` copies the files in, then `02-run-chroot.sh` configures them.

### Why that name

pi-gen doesn't care what the folder is called, because `STAGE_LIST` decides what runs. The `stage-` prefix just follows pi-gen's convention. A distinct name like `stage-camper` avoids confusion with pi-gen's own `stage3`, which builds the desktop.

The stage also lives in your repo, not inside pi-gen. `build.sh` copies it into a fresh pi-gen checkout for each build. That way you can move to a newer pi-gen version by changing one tag, without merging your changes into their code.

---

## 8. Contents of the hotspot, first-boot service and first-boot script files

**Question:** What would the contents of these files be? camper-hotspot.nmconnection.in, camper-firstboot.service, camper-firstboot.sh

These are the same three files from my earlier answer. Going over them again, I fixed a few problems, listed at the end.

### `image/stage-camper/01-system/files/camper-hotspot.nmconnection.in`

A NetworkManager connection profile that makes the Pi create its own Wi-Fi network. The `.in` suffix marks it as a template: `build.sh` fills in the network name and password from `secrets.env`. *(Replaced in section 9 by `camper-wifi.nmconnection.in`.)*

```ini
# Camper Wi-Fi hotspot. Template: build.sh fills in the SSID and PSK from secrets.env.
# Installed as /etc/NetworkManager/system-connections/camper-hotspot.nmconnection,
# owned by root, mode 600, otherwise NetworkManager ignores it.
# Note: no comments at the end of a line, they would become part of the value.

[connection]
id=camper-hotspot
type=wifi
interface-name=wlan0
autoconnect=true

[wifi]
mode=ap
ssid=${HOTSPOT_SSID}
band=bg

[wifi-security]
key-mgmt=wpa-psk
proto=rsn
pairwise=ccmp
group=ccmp
pmf=1
psk=${HOTSPOT_PSK}

[ipv4]
method=shared
address1=10.42.0.1/24

[ipv6]
method=ignore
```

- **`mode=ap` + `method=shared`:** the Pi acts as the access point and hands out addresses itself (DHCP through `dnsmasq-base`). Phones get `10.42.0.x`, and the Pi is always `10.42.0.1`.
- **`band=bg`:** 2.4 GHz. It has better range through camper walls, and every device supports it.
- **`proto=rsn`, `ccmp`:** WPA2 with AES only.
- **`pmf=1`:** turns off Protected Management Frames, which avoids connection problems some phones have with the Pi's Wi-Fi chip in hotspot mode.
- **Password length:** `HOTSPOT_PSK` must be 8–63 characters.
- **Wi-Fi country:** keep `WPA_COUNTRY` in `image/config`. Without it, the Pi's Wi-Fi stays blocked.

In `build.sh`, list the variables explicitly so `envsubst` only replaces those two:

```bash
envsubst '${HOTSPOT_SSID} ${HOTSPOT_PSK}' \
  < stage-camper/01-system/files/camper-hotspot.nmconnection.in \
  > "$WORK/stage-camper/01-system/files/camper-hotspot.nmconnection"
```

### `image/stage-camper/01-system/files/camper-firstboot.service`

A systemd unit that runs the setup script once, before the services that need the generated passwords start.

```ini
[Unit]
Description=Camper first boot: generate MQTT passwords, enable read-only root
# Runs only until the script has finished successfully once.
ConditionPathExists=!/var/lib/camper-firstboot/done
# Services that use the generated passwords wait until this one is finished.
Before=mosquitto.service camper-controller.service nginx.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/camper-firstboot.sh
StateDirectory=camper-firstboot

[Install]
WantedBy=multi-user.target
```

- **`Type=oneshot`:** systemd waits for the script to exit before starting the services listed in `Before=`. Oneshot units have no start timeout by default, so the slow read-only-root step won't be killed.
- **`Before=`:** only sets the order. On later boots the unit is skipped, and Mosquitto, the controller and nginx start normally.
- **`StateDirectory=`:** makes systemd create `/var/lib/camper-firstboot/`, where the script leaves its "done" marker.
- **Enabling:** the symlink in `01-system/01-run.sh` enables the unit at build time. The `[Install]` section is there so `systemctl enable` also works by hand.

### `image/stage-camper/01-system/files/camper-firstboot.sh`

```bash
#!/bin/bash
# One-time setup on the first boot of a freshly flashed card.
# Safe to run again: every step overwrites its previous result.
set -euo pipefail

PASSWD=/etc/mosquitto/passwd
ACL=/etc/mosquitto/acl
CONTROLLER_CONFIG=/etc/camper-controller/config.yaml
DASHBOARD_CONFIG=/opt/camper-automation/dashboard/config.js
DONE=/var/lib/camper-firstboot/done

# Hex only: nothing that needs escaping in sed, YAML or JavaScript.
CTRL_PW=$(openssl rand -hex 16)
DASH_PW=$(openssl rand -hex 16)

echo "Creating MQTT users"
mosquitto_passwd -c -b "$PASSWD" controller "$CTRL_PW"
mosquitto_passwd    -b "$PASSWD" dashboard  "$DASH_PW"
# Mosquitto reads these files as the mosquitto user and warns about world-readable ones.
chown mosquitto:mosquitto "$PASSWD" "$ACL"
chmod 600 "$PASSWD" "$ACL"

echo "Writing controller config"
# The controller config has a single "password:" line, under mqtt:.
sed -i "s/^\(\s*password:\).*/\1 $CTRL_PW/" "$CONTROLLER_CONFIG"

echo "Writing dashboard config"
cat > "$DASHBOARD_CONFIG" <<EOF
const CONFIG = { username: "dashboard", password: "$DASH_PW" };
EOF

echo "Enabling read-only root filesystem"
# Has to run on the real Pi: it builds an initramfs for the running kernel,
# which is why this can't happen during the image build.
raspi-config nonint do_overlayfs 0

mkdir -p "$(dirname "$DONE")"
touch "$DONE"
echo "First boot setup done, rebooting"
systemctl --no-block reboot
```

`--no-block` lets the script exit right away instead of waiting for the reboot it just queued. If anything fails before `touch "$DONE"`, the script runs again on the next boot. You can see its progress with `journalctl -u camper-firstboot`.

### What changed compared to my earlier version

- **Run-once check:** the unit now checks its own `done` marker instead of `/etc/mosquitto/passwd`. Before, a failure halfway through (password file already written, overlay not yet enabled) meant the script never ran again.
- **Password generation:** `openssl rand -hex` replaces `tr … | head`. With `set -o pipefail`, the old version could abort the script when `head` closed the pipe.
- **ACL permissions:** the script now also sets the owner and mode of the ACL file, not just the password file.
- **Hotspot:** added `interface-name=wlan0` and `pmf=1`.

Three more changes outside these files:

- **`overlayroot` in `00-app/00-packages`:** recent `raspi-config` versions use this package for the read-only root and try to install it with apt if it's missing. A camper often has no internet on first boot, so install it at build time.
- **`envsubst` in `build.sh`:** list the two variables explicitly, as shown above.
- **`dashboard/index.html`:** load `config.js` before `app.js`, because `app.js` uses `CONFIG`:
  ```html
  <script src="vendor/mqtt.min.js"></script>
  <script src="config.js"></script>
  <script src="app.js"></script>
  ```

---

## 9. Connecting to a Wi-Fi router instead of being a hotspot

**Question:** The camper is not the hotspot itself, it should connect to a Wi-Fi router.

Then the hotspot profile becomes a normal Wi-Fi client profile. Nothing else in the design changes, except a few files that refer to the hotspot.

### `image/stage-camper/01-system/files/camper-wifi.nmconnection.in`

This replaces `camper-hotspot.nmconnection.in`.

```ini
# Connects the Pi to the camper's Wi-Fi router.
# Template: build.sh fills in the SSID and password from secrets.env.
# Installed as /etc/NetworkManager/system-connections/camper-wifi.nmconnection,
# owned by root, mode 600, otherwise NetworkManager ignores it.
# Note: no comments at the end of a line, they would become part of the value.

[connection]
id=camper-wifi
type=wifi
interface-name=wlan0
autoconnect=true
# Never give up: the router may still be booting when the Pi starts.
autoconnect-retries=0

[wifi]
mode=infrastructure
ssid=${WIFI_SSID}
# Wi-Fi power saving makes the Pi slow to respond or drop off the network.
powersave=2

[wifi-security]
key-mgmt=wpa-psk
psk=${WIFI_PSK}

[ipv4]
method=auto

[ipv6]
method=auto
```

- **`method=auto`:** the router gives the Pi its address through DHCP.
- **`autoconnect-retries=0`:** in a camper, the Pi and the router usually power up together, and the router takes longer to boot. With this setting the Pi keeps trying until the network is there.
- **`powersave=2`:** turns Wi-Fi power saving off so the dashboard stays responsive.
- **WPA3-only routers:** use `key-mgmt=sae` instead. For WPA2, or mixed WPA2/WPA3, keep `wpa-psk`.

pi-gen can also create a basic Wi-Fi profile itself with its `WPA_ESSID` and `WPA_PASSWORD` settings. That profile doesn't set power saving or retries, though. Use one approach or the other, not both, or you'll end up with two profiles for the same network.

### How you find the dashboard now

The router now decides the Pi's address, so the fixed `10.42.0.1` no longer applies.

1. **`http://camper.local`** works out of the box through mDNS (Avahi is already in Raspberry Pi OS). iPhone, Mac, Windows and Linux resolve it, but not every Android phone does.
2. **Reserve an address on the router (recommended as well).** Most 4G/5G camper routers support this, under a name like "DHCP reservation" or "static lease". The Pi then always gets the same IP, and you can bookmark `http://192.168.x.50`.
3. **If the router can't do that,** set a fixed address in the profile instead. Use your router's subnet and pick an address outside its DHCP range:
   ```ini
   [ipv4]
   method=manual
   address1=192.168.8.50/24,192.168.8.1
   dns=192.168.8.1;
   ```

### Other files to update

`image/secrets.example.env`:
```bash
FIRST_USER_PASS=change-me
PUBKEY_SSH_FIRST_USER="ssh-ed25519 AAAA... you@laptop"
WIFI_SSID=YourCamperRouter
WIFI_PSK=router-wifi-password
```

`image/build.sh`, the `envsubst` line:
```bash
envsubst '${WIFI_SSID} ${WIFI_PSK}' \
  < stage-camper/01-system/files/camper-wifi.nmconnection.in \
  > "$WORK/stage-camper/01-system/files/camper-wifi.nmconnection"
```

`image/stage-camper/01-system/01-run.sh`, the first install line:
```bash
install -m 600 files/camper-wifi.nmconnection "${ROOTFS_DIR}/etc/NetworkManager/system-connections/"
```

`image/stage-camper/00-app/00-packages`: remove `dnsmasq-base`. It was only needed to hand out addresses as a hotspot.

`image/config`: keep `WPA_COUNTRY`, because Wi-Fi stays blocked without it.

**Unchanged:** the first-boot script, Mosquitto (still only reachable on the Pi itself), and nginx. nginx is now reachable from every device on the router's network.

### Worth knowing

- **Only connect it to your own router, not a campsite Wi-Fi.** Everyone on that network could open the dashboard and switch the boiler, and the MQTT password in `config.js` is readable by anyone who loads the page.
- **Changing the Wi-Fi name or password:** with the read-only root, changes made with `nmcli` are lost at the next reboot. Either rebuild the image with the new `secrets.env`, or turn the overlay off temporarily: `sudo raspi-config nonint do_overlayfs 1`, reboot, make the change, then turn it back on. *(With the writable root chosen later, `nmcli` changes persist.)*
- **Fallback if Wi-Fi doesn't connect** (wrong password, new router): plug an Ethernet cable from the Pi into the router. The wired port gets an address automatically, so you can still SSH in.
- **Home Wi-Fi too (optional):** to also connect at home, for example for updates while parked, add a second profile with a different `id` and SSID. The Pi joins whichever network is in range. If both are, `autoconnect-priority` decides which one wins.

---

## 10. Total structure (first version)

**Question:** What's the folder/file structure of the total project now?

*(Superseded by section 16.)*

```
camper-automation/
├── README.md
├── .gitignore
├── .gitattributes                      # forces LF line endings (scripts break with CRLF)
│
├── docs/
│   └── mqtt-topics.md                  # topic contract between controller and dashboard
│
├── controller/                         # Python service: MQTT ↔ GPIO + boiler thermostat
│   ├── pyproject.toml
│   ├── src/
│   │   └── camper_controller/
│   │       ├── __init__.py
│   │       ├── __main__.py             # python -m camper_controller
│   │       ├── app.py                  # wiring: config → devices → MQTT → control loop
│   │       ├── config.py               # load + validate the YAML
│   │       ├── mqtt_bridge.py          # topics ↔ device methods, retained state, Last Will
│   │       ├── state_store.py          # remembers the last setpoint
│   │       ├── devices/                # logic, no hardware imports
│   │       │   ├── __init__.py
│   │       │   ├── switch.py
│   │       │   └── boiler.py
│   │       └── hardware/               # the only code that touches the Pi
│   │           ├── __init__.py
│   │           ├── relay.py            # wraps gpiozero OutputDevice
│   │           └── ds18b20.py          # 1-Wire temperature sensor
│   └── tests/
│       ├── conftest.py                 # fake relay + fake sensor
│       ├── test_boiler.py
│       ├── test_switch.py
│       └── test_mqtt_bridge.py
│
├── dashboard/                          # static web app, MQTT over WebSockets
│   ├── index.html
│   ├── app.js
│   ├── style.css
│   ├── config.example.js               # real config.js is generated on first boot
│   ├── manifest.webmanifest            # "Add to home screen"
│   └── vendor/
│       └── mqtt.min.js                 # committed, not loaded from a CDN
│
├── config/                             # configuration installed on the Pi
│   ├── controller.example.yaml         # pins, topics, boiler limits
│   └── mosquitto/
│       ├── camper.conf                 # listeners on localhost: 1883 MQTT, 9001 WebSockets
│       └── acl                         # dashboard may only publish to /set topics
│
├── deploy/
│   ├── camper-controller.service       # systemd unit
│   └── nginx-camper.conf               # serves dashboard + proxies /mqtt to Mosquitto
│
└── image/                              # builds the SD card image
    ├── build.sh                        # clones pi-gen, copies everything in, builds
    ├── config                          # pi-gen settings: hostname, user, locale, WPA_COUNTRY
    ├── secrets.example.env             # Wi-Fi SSID/password, SSH key, user password
    └── stage-camper/                   # your own pi-gen stage, runs after stage2 (Lite)
        ├── prerun.sh
        ├── EXPORT_IMAGE
        ├── 00-app/
        │   ├── 00-packages             # mosquitto, nginx, python3-gpiozero, overlayroot, …
        │   ├── 01-run.sh               # copies app + configs into the image
        │   └── 02-run-chroot.sh        # service user, venv, enables services
        └── 01-system/
            ├── 01-run.sh               # Wi-Fi profile, 1-Wire, watchdog, first-boot unit
            └── files/
                ├── camper-wifi.nmconnection.in
                ├── camper-firstboot.service
                └── camper-firstboot.sh
```

Compared with earlier versions, three things are gone:
- `deploy/install.sh`, because the image stage does its job now.
- `camper-hotspot.nmconnection.in`, replaced by `camper-wifi.nmconnection.in`.
- `dnsmasq-base` from the package list, because it was only needed for the hotspot.

---

## 11. Zigbee sensors through Zigbee2MQTT

**Question:** There are also Zigbee devices to measure temperature and humidity; these are connected through Zigbee2MQTT.

Zigbee2MQTT fits the existing design as one more MQTT client on the same Mosquitto broker, running as its own service. The controller doesn't need to know about it. Zigbee2MQTT publishes the sensor readings, and the dashboard subscribes to them just like it does to the camper topics.

I've assumed Zigbee2MQTT runs on this same Pi with a USB Zigbee coordinator stick, so it goes into the image. If it already runs on another machine, skip the image parts. In that case Mosquitto also needs a listener on the network, since right now it only accepts connections from the Pi itself.

```
Zigbee sensors ))) USB coordinator ── zigbee2mqtt ──────┐
                                                        ├── Mosquitto ── nginx /mqtt ── dashboard
relays + boiler sensor ── camper-controller ────────────┘
```

### The conflict: Zigbee2MQTT has to write to the SD card

Zigbee2MQTT stores its network key and the list of paired sensors in its data folder. The read-only root keeps all writes in RAM, so after every reboot or power cut the sensors would be gone and you'd have to pair them again.

My recommendation is to **drop the read-only root and reduce SD card writes instead**. The files below are written for that:

- **Remove from the setup:** the overlay step and reboot at the end of the first-boot script, and `overlayroot` from the package list.
- **Keep logs in RAM:** journald stores logs in memory, and Zigbee2MQTT logs to the console only, so neither writes log files to the card.
- **Side benefits:** Wi-Fi changes made with `nmcli` and the boiler setpoint survive a reboot again.
- **Remaining risk:** a power cut during a write can still damage the card. To reduce that:
  - use a high-endurance SD card;
  - keep a backup of the Zigbee2MQTT data;
  - optionally, power the Pi straight from the leisure battery rather than through the main switch. A Pi 4 uses roughly 0.25 A at 12 V, about 6 Ah per day.

### What's new or changed

```
camper-automation/
├── config/
│   ├── mosquitto/
│   │   └── acl                        # changed: zigbee2mqtt user, dashboard may read zigbee2mqtt/#
│   └── zigbee2mqtt/
│       └── configuration.yaml         # new
├── dashboard/
│   ├── index.html                     # changed: climate section
│   └── app.js                         # changed: reads JSON fields, subscribes to zigbee2mqtt/+
├── deploy/
│   └── zigbee2mqtt.service            # new
├── docs/
│   └── mqtt-topics.md                 # changed: add the Zigbee2MQTT topics
└── image/
    ├── build.sh                       # changed: clones Zigbee2MQTT at a pinned release
    └── stage-camper/
        ├── 00-app/
        │   ├── 00-packages            # changed: + nodejs, npm, − overlayroot
        │   ├── 01-run.sh              # changed: copies Zigbee2MQTT + its config
        │   └── 02-run-chroot.sh       # changed: zigbee2mqtt user, pnpm install + build
        └── 01-system/
            ├── 01-run.sh              # changed: logs in RAM
            └── files/
                ├── camper-firstboot.service   # changed: also runs before zigbee2mqtt
                └── camper-firstboot.sh        # changed: zigbee2mqtt MQTT user, no overlay
```

The controller and the nginx config don't change.

### `config/zigbee2mqtt/configuration.yaml`

*(Became the template `configuration.yaml.in` in section 12.)*

```yaml
# Installed as /var/lib/zigbee2mqtt/configuration.yaml.
# Zigbee2MQTT writes to this file itself (generated network key, device names),
# so the copy on the Pi will drift from this one. That's expected.

homeassistant:
  enabled: false

mqtt:
  base_topic: zigbee2mqtt
  server: mqtt://localhost:1883
  user: zigbee2mqtt
  password: '!secret password'      # secret.yaml is written on first boot

serial:
  # /dev/ttyUSB0 for Sonoff ZBDongle-P/-E, /dev/ttyACM0 for ConBee/SkyConnect.
  # A /dev/serial/by-id/... path is more reliable once you know it.
  port: /dev/ttyUSB0
  # zstack (ZBDongle-P, CC2652), ember (ZBDongle-E, EFR32), deconz (ConBee)
  adapter: zstack

frontend:
  enabled: true
  host: 127.0.0.1                    # only reachable through an SSH tunnel
  port: 8080

advanced:
  # Choose before pairing: changing it later means pairing every device again.
  # Pick one that doesn't overlap your router's 2.4 GHz Wi-Fi channel (15, 20 or 25 are common).
  channel: 25
  network_key: GENERATE
  pan_id: GENERATE
  ext_pan_id: GENERATE
  log_output:
    - console                        # goes to the journal (in RAM), no log files on the card

device_options:
  # Retained, so a dashboard you open shows the last values right away
  # instead of waiting for the next sensor report.
  retain: true

availability:
  enabled: true
```

### `deploy/zigbee2mqtt.service`

```ini
[Unit]
Description=Zigbee2MQTT
After=network.target mosquitto.service

[Service]
Environment=NODE_ENV=production
Environment=ZIGBEE2MQTT_DATA=/var/lib/zigbee2mqtt
ExecStart=/usr/bin/node index.js
WorkingDirectory=/opt/zigbee2mqtt
User=zigbee2mqtt
SupplementaryGroups=dialout
StateDirectory=zigbee2mqtt
StateDirectoryMode=0700
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
```

The code lives in `/opt/zigbee2mqtt` and the data (network key, paired devices) in `/var/lib/zigbee2mqtt`. `StateDirectoryMode=0700` keeps the network key readable only by the service. The `dialout` group gives access to the USB stick.

### Image changes

`image/build.sh`, after the `cp -r ../controller …` line:
```bash
Z2M_TAG="<latest release tag from github.com/Koenkk/zigbee2mqtt/releases>"
git clone --depth 1 --branch "$Z2M_TAG" https://github.com/Koenkk/zigbee2mqtt.git \
  "$WORK/stage-camper/00-app/files/zigbee2mqtt"
```

`00-app/00-packages`: add `nodejs` and `npm`, and remove `overlayroot`. Zigbee2MQTT 2.x needs Node.js 20 or newer. The `nodejs` package in Raspberry Pi OS Trixie meets that.

`00-app/01-run.sh`, add:
```bash
cp -r files/zigbee2mqtt "${ROOTFS_DIR}/opt/zigbee2mqtt"
install -m 644 files/deploy/zigbee2mqtt.service "${ROOTFS_DIR}/etc/systemd/system/"
install -D -m 600 files/config/zigbee2mqtt/configuration.yaml \
  "${ROOTFS_DIR}/var/lib/zigbee2mqtt/configuration.yaml"
```

`00-app/02-run-chroot.sh`, add:
```bash
useradd --system --no-create-home --shell /usr/sbin/nologin --groups dialout zigbee2mqtt
chown -R zigbee2mqtt:zigbee2mqtt /var/lib/zigbee2mqtt

npm install -g pnpm
(cd /opt/zigbee2mqtt && pnpm install --frozen-lockfile && pnpm run build)
systemctl enable zigbee2mqtt
```

Building at image time matters. Otherwise Zigbee2MQTT builds itself on its first start, which is slow on the Pi. Under emulation this adds roughly 10–20 minutes to the image build.

`01-system/01-run.sh`, add:
```bash
# Logs in RAM only: fewer SD card writes. Logs are gone after a reboot.
install -d "${ROOTFS_DIR}/etc/systemd/journald.conf.d"
printf '[Journal]\nStorage=volatile\nRuntimeMaxUse=32M\n' \
  > "${ROOTFS_DIR}/etc/systemd/journald.conf.d/volatile.conf"
```

`camper-firstboot.service`, change these two lines:
```ini
Description=Camper first boot: generate MQTT passwords
Before=mosquitto.service camper-controller.service nginx.service zigbee2mqtt.service
```

`camper-firstboot.sh`, full new version:
```bash
#!/bin/bash
# One-time setup on the first boot of a freshly flashed card.
# Safe to run again: every step overwrites its previous result.
set -euo pipefail

PASSWD=/etc/mosquitto/passwd
ACL=/etc/mosquitto/acl
CONTROLLER_CONFIG=/etc/camper-controller/config.yaml
DASHBOARD_CONFIG=/opt/camper-automation/dashboard/config.js
Z2M_SECRET=/var/lib/zigbee2mqtt/secret.yaml
DONE=/var/lib/camper-firstboot/done

# Hex only: nothing that needs escaping in sed, YAML or JavaScript.
CTRL_PW=$(openssl rand -hex 16)
DASH_PW=$(openssl rand -hex 16)
Z2M_PW=$(openssl rand -hex 16)

echo "Creating MQTT users"
mosquitto_passwd -c -b "$PASSWD" controller  "$CTRL_PW"
mosquitto_passwd    -b "$PASSWD" dashboard   "$DASH_PW"
mosquitto_passwd    -b "$PASSWD" zigbee2mqtt "$Z2M_PW"
chown mosquitto:mosquitto "$PASSWD" "$ACL"
chmod 600 "$PASSWD" "$ACL"

echo "Writing controller config"
sed -i "s/^\(\s*password:\).*/\1 $CTRL_PW/" "$CONTROLLER_CONFIG"

echo "Writing dashboard config"
cat > "$DASHBOARD_CONFIG" <<EOF
const CONFIG = { username: "dashboard", password: "$DASH_PW" };
EOF

echo "Writing Zigbee2MQTT secret"
printf 'password: %s\n' "$Z2M_PW" > "$Z2M_SECRET"
chown zigbee2mqtt:zigbee2mqtt "$Z2M_SECRET"
chmod 600 "$Z2M_SECRET"

mkdir -p "$(dirname "$DONE")"
touch "$DONE"
echo "First boot setup done"
```

Without the overlay step, no reboot is needed. Mosquitto, the controller and Zigbee2MQTT start as soon as this script finishes.

### `config/mosquitto/acl`

```
user controller
topic readwrite camper/#

user zigbee2mqtt
topic readwrite zigbee2mqtt/#

user dashboard
topic read  camper/#
topic read  zigbee2mqtt/#
topic write camper/+/set
topic write camper/+/+/set
```

The dashboard can only read Zigbee2MQTT topics. Without write access, it can't open the network for pairing or remove devices.

### Dashboard

Zigbee2MQTT publishes JSON on `zigbee2mqtt/<name>`, for example `{"temperature": 21.4, "humidity": 56, "battery": 92, "linkquality": 87}`. An optional `data-field` attribute picks one value out of that:

```html
<h2>Climate</h2>
<p>Living: <span data-state="zigbee2mqtt/living" data-field="temperature"></span> °C ·
   <span data-state="zigbee2mqtt/living" data-field="humidity"></span> %</p>
<p>Bedroom: <span data-state="zigbee2mqtt/bedroom" data-field="temperature"></span> °C ·
   <span data-state="zigbee2mqtt/bedroom" data-field="humidity"></span> %</p>
```

```js
// dashboard/app.js
client.on("connect", () => client.subscribe(["camper/#", "zigbee2mqtt/+"]));

client.on("message", (topic, payload) => {
  const text = payload.toString();
  if (topic === "camper/controller/status") {
    document.getElementById("offline").hidden = text === "online";
  }
  document.querySelectorAll(`[data-state="${topic}"]`).forEach(el => {
    const value = el.dataset.field ? readField(text, el.dataset.field) : text;
    if (value === undefined) return;
    if (el.type === "checkbox") el.checked = value === "ON";
    else if ("value" in el) el.value = value;
    else el.textContent = value;
  });
});

function readField(text, field) {
  try { return JSON.parse(text)[field]; } catch { return undefined; }
}
```

`zigbee2mqtt/+` matches only the device topics. It skips the large `zigbee2mqtt/bridge/...` messages.

### Worth knowing

- **Pairing:** open the Zigbee2MQTT frontend through an SSH tunnel: `ssh -L 8080:localhost:8080 camper-admin@camper.local`, then go to `http://localhost:8080`. Click *Permit join*, press the sensor's pairing button, and rename it to the name the dashboard uses (`living`, `bedroom`). The name becomes the topic, so avoid spaces and slashes.
- **USB stick placement:** put the coordinator on a USB extension cable in a black USB 2.0 port. The Pi's blue USB 3 ports interfere with 2.4 GHz Zigbee.
- **Backup:** run `ssh camper-admin@camper.local sudo tar czf - -C /var/lib zigbee2mqtt > z2m-backup.tgz`. After flashing a new card, restore this folder and the sensors work again without pairing, as long as you use the same coordinator stick. This is now part of updating: flashing a new image wipes the Zigbee data.
- **Boiler control:** keep it on the wired DS18B20 sensor. A Zigbee sensor can go silent (empty battery, radio trouble), which is fine for a display but not for something that switches a heater.

**Question asked:** which storage approach should the image use (writable root, read-only root + data partition, or read-only root with a maintenance mode)?
**Answer:** "I also want to predefine some paired sensors."

---

## 12. Predefining paired sensors

You can predefine sensors, with one condition: each sensor has to be paired once, physically, with the real coordinator stick. Pairing is the sensor joining the Zigbee network and receiving its encryption key, so it can't be done on paper. What the image can hold is the **result** of that pairing. Every card you flash then starts with those sensors already known.

### Where pairing information lives

| Where | What it holds |
|---|---|
| **The sensor** | The network it joined: network key, PAN ID, channel |
| **The coordinator stick** | The network itself and which devices are in it. It keeps this in its own memory, separate from the SD card. |
| **Zigbee2MQTT's data on the SD card** | What each device is (model, capabilities), its friendly name, and a backup of the stick (`coordinator_backup.json`) |

For predefined sensors to work on a freshly flashed card, the image needs three things:
1. **Fixed network settings.** The values from the pairing session replace `GENERATE`.
2. **Zigbee2MQTT's device files:** `database.db` and `devices.yaml`.
3. **The same coordinator stick.** If the stick gets replaced or reset, Zigbee2MQTT restores the network onto it from `coordinator_backup.json`. That works for TI (`zstack`) and Silicon Labs (`ember`) sticks, though some sensors may still need pairing again.

### Changes to the structure

```
camper-automation/
├── config/
│   └── zigbee2mqtt/
│       ├── configuration.yaml.in      # was configuration.yaml; network settings come from secrets.env
│       ├── devices.yaml               # new: the predefined sensors (IEEE address → name)
│       └── database.db                # new: Zigbee2MQTT's device list from the pairing session
└── image/
    ├── build.sh                       # changed: renders configuration.yaml, copies the backup
    ├── secrets.example.env            # changed: + Zigbee network key and PAN IDs
    ├── coordinator_backup.json        # new, gitignored: contains the network key
    └── stage-camper/00-app/01-run.sh  # changed: installs the seed into /var/lib/zigbee2mqtt
```

Add `image/coordinator_backup.json` to `.gitignore`. `database.db` is plain JSON lines and contains no keys, so it can go into git, and you'll see readable diffs when sensors change.

### `config/zigbee2mqtt/configuration.yaml.in` (the parts that change)

```yaml
# Device names live in a separate file, so the predefined sensors can be versioned.
devices: devices.yaml

advanced:
  # Fixed, not GENERATE: the predefined sensors were paired with exactly these values.
  # They come from secrets.env. Changing any of them means pairing every sensor again.
  channel: 25
  network_key: ${Z2M_NETWORK_KEY}
  pan_id: ${Z2M_PAN_ID}
  ext_pan_id: ${Z2M_EXT_PAN_ID}
  log_output:
    - console
```

The rest of the file (`mqtt`, `serial`, `frontend`, `device_options`, `availability`) stays as it was.

### `config/zigbee2mqtt/devices.yaml`

```yaml
# Written by Zigbee2MQTT when you rename a device; copied back from the Pi after pairing.
# The names must match the topics in dashboard/index.html (zigbee2mqtt/<name>).
'0x00158d0008a1b2c3':
  friendly_name: living
'0x00158d0008a1b2c4':
  friendly_name: bedroom
'0x00158d0008a1b2c5':
  friendly_name: outside
```

These IEEE addresses are placeholders. The real ones come from your pairing session. Before the first session, the file contains only `{}`.

### `image/secrets.example.env` (additions)

```bash
# Zigbee network: generate once, then never change (changing = pair every sensor again).
#   python3 -c "import secrets; print(list(secrets.token_bytes(16)))"  -> Z2M_NETWORK_KEY
#   python3 -c "import secrets; print(secrets.randbelow(0xFFFD) + 1)"  -> Z2M_PAN_ID
#   python3 -c "import secrets; print(list(secrets.token_bytes(8)))"   -> Z2M_EXT_PAN_ID
Z2M_NETWORK_KEY="[...16 numbers...]"
Z2M_PAN_ID=12345
Z2M_EXT_PAN_ID="[...8 numbers...]"
```

### `image/build.sh` (after the `cp -r ../controller …` line)

```bash
Z2M_FILES="$WORK/stage-camper/00-app/files/config/zigbee2mqtt"
envsubst '${Z2M_NETWORK_KEY} ${Z2M_PAN_ID} ${Z2M_EXT_PAN_ID}' \
  < ../config/zigbee2mqtt/configuration.yaml.in > "$Z2M_FILES/configuration.yaml"
if [ -f coordinator_backup.json ]; then
  cp coordinator_backup.json "$Z2M_FILES/"
fi
```

### `image/stage-camper/00-app/01-run.sh`

Replace the single `configuration.yaml` install line with:

```bash
Z2M_SRC=files/config/zigbee2mqtt
Z2M_DATA="${ROOTFS_DIR}/var/lib/zigbee2mqtt"
install -d -m 700 "$Z2M_DATA"
# database.db and coordinator_backup.json only exist after the first pairing session.
for f in configuration.yaml devices.yaml database.db coordinator_backup.json; do
  if [ -f "$Z2M_SRC/$f" ]; then install -m 600 "$Z2M_SRC/$f" "$Z2M_DATA/"; fi
done
```

The `chown -R zigbee2mqtt:zigbee2mqtt /var/lib/zigbee2mqtt` in `02-run-chroot.sh` already covers these files.

### Pairing session (once, and again whenever you add a sensor)

1. Generate the three network values and put them in `secrets.env`. Build, flash, and boot the Pi with the coordinator stick.
2. Pair the sensors through the frontend: run `ssh -L 8080:localhost:8080 camper-admin@camper.local` and open `http://localhost:8080`. Rename each sensor to the name the dashboard uses.
3. Stop Zigbee2MQTT so it writes out its files, then copy them off:
   ```bash
   ssh camper-admin@camper.local \
     'sudo systemctl stop zigbee2mqtt && sudo tar czf - -C /var/lib/zigbee2mqtt database.db devices.yaml coordinator_backup.json' \
     > z2m-seed.tgz
   ```
4. Put `database.db` and `devices.yaml` in `config/zigbee2mqtt/` and commit them. Put `coordinator_backup.json` in `image/`; it's gitignored.
5. Rebuild. Every card flashed from now on has these sensors.

After flashing a new card, each sensor's values appear on the dashboard when it next reports, usually within a few minutes.

This seed belongs to one camper: one stick and one set of sensors. A second camper needs its own pairing session, its own seed and its own network key.

### Effect on the storage question

With the sensors baked into the image, the read-only root works again. The predefined sensors come from the image itself, so they survive every reboot and power cut. Pairings made after the last build live in RAM until the next reboot, so do step 3 before you reboot.

**Question asked:** keep the read-only root or switch to a writable root?
**Answer:** **Writable root.**

---

## 13. Writable root: final build scripts

With a writable root, the files from my Zigbee answer apply as written: the first-boot script without the overlay step, journald logs in RAM, and no `overlayroot` package. The sensor seed from the last answer works the same way. It's the starting state of every freshly flashed card, and new pairings stay on the card.

### What this changes compared with the read-only setup

- **First boot reboots only once** (to grow the partition). The first-boot script itself no longer reboots.
- **Wi-Fi changes made with `nmcli` persist.** Flashing a new card resets them to what's in `secrets.env`, so keep that file up to date.
- **The boiler setpoint survives power cuts.** It's stored in `/var/lib/camper-controller/state.json`.
- **New sensor pairings persist on the card.** Still copy the files back into the repo after pairing (steps 3–5 of the pairing session), so a reflashed card has them too. That copy also serves as your Zigbee backup, so you don't need the separate backup command.

### Final versions of the build scripts

These four were changed in pieces over several answers. Here they are in full.

`image/stage-camper/00-app/00-packages`
```
mosquitto
mosquitto-clients
nginx
python3-venv
python3-gpiozero
python3-lgpio
nodejs
npm
```

`image/stage-camper/00-app/01-run.sh`
```bash
#!/bin/bash -e
# Runs on the build host: copies the apps and their configs into the image.

APP="${ROOTFS_DIR}/opt/camper-automation"
install -d "$APP"
cp -r files/controller files/dashboard "$APP/"
cp -r files/zigbee2mqtt "${ROOTFS_DIR}/opt/zigbee2mqtt"

install -m 644 files/deploy/camper-controller.service  "${ROOTFS_DIR}/etc/systemd/system/"
install -m 644 files/deploy/zigbee2mqtt.service        "${ROOTFS_DIR}/etc/systemd/system/"
install -m 644 files/deploy/nginx-camper.conf          "${ROOTFS_DIR}/etc/nginx/sites-available/camper"
install -m 644 files/config/mosquitto/camper.conf      "${ROOTFS_DIR}/etc/mosquitto/conf.d/"
install -m 644 files/config/mosquitto/acl              "${ROOTFS_DIR}/etc/mosquitto/acl"
install -D -m 640 files/config/controller.example.yaml "${ROOTFS_DIR}/etc/camper-controller/config.yaml"

# Zigbee2MQTT data: config plus the predefined sensors from the pairing session.
# database.db and coordinator_backup.json only exist after the first session.
Z2M_SRC=files/config/zigbee2mqtt
Z2M_DATA="${ROOTFS_DIR}/var/lib/zigbee2mqtt"
install -d -m 700 "$Z2M_DATA"
for f in configuration.yaml devices.yaml database.db coordinator_backup.json; do
  if [ -f "$Z2M_SRC/$f" ]; then install -m 600 "$Z2M_SRC/$f" "$Z2M_DATA/"; fi
done
```

`image/stage-camper/00-app/02-run-chroot.sh`
```bash
#!/bin/bash -e
# Runs inside the image.

# Service users
useradd --system --no-create-home --shell /usr/sbin/nologin --groups gpio camper
useradd --system --no-create-home --shell /usr/sbin/nologin --groups dialout zigbee2mqtt
chgrp camper /etc/camper-controller/config.yaml
chown -R zigbee2mqtt:zigbee2mqtt /var/lib/zigbee2mqtt

# Controller
python3 -m venv --system-site-packages /opt/camper-automation/venv
/opt/camper-automation/venv/bin/pip install /opt/camper-automation/controller

# Zigbee2MQTT: build now, not on first start
npm install -g pnpm
(cd /opt/zigbee2mqtt && pnpm install --frozen-lockfile && pnpm run build)

# nginx: serve the dashboard instead of the default site
rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/camper /etc/nginx/sites-enabled/camper

systemctl enable mosquitto nginx camper-controller zigbee2mqtt
```

`image/stage-camper/01-system/01-run.sh`
```bash
#!/bin/bash -e
# Runs on the build host: system settings.

# Wi-Fi: join the camper's router
install -m 600 files/camper-wifi.nmconnection "${ROOTFS_DIR}/etc/NetworkManager/system-connections/"

# First boot: generate the MQTT passwords
install -m 644 files/camper-firstboot.service "${ROOTFS_DIR}/etc/systemd/system/"
install -m 755 files/camper-firstboot.sh      "${ROOTFS_DIR}/usr/local/sbin/"
ln -sf /etc/systemd/system/camper-firstboot.service \
       "${ROOTFS_DIR}/etc/systemd/system/multi-user.target.wants/camper-firstboot.service"

# 1-Wire temperature sensor on GPIO4 (so don't use GPIO4 for a relay)
echo "dtoverlay=w1-gpio,gpiopin=4" >> "${ROOTFS_DIR}/boot/firmware/config.txt"

# Hardware watchdog: reboot if the Pi hangs
install -d "${ROOTFS_DIR}/etc/systemd/system.conf.d"
printf '[Manager]\nRuntimeWatchdogSec=15\n' > "${ROOTFS_DIR}/etc/systemd/system.conf.d/watchdog.conf"

# Logs in RAM only: fewer SD card writes. Logs are gone after a reboot.
install -d "${ROOTFS_DIR}/etc/systemd/journald.conf.d"
printf '[Journal]\nStorage=volatile\nRuntimeMaxUse=32M\n' \
  > "${ROOTFS_DIR}/etc/systemd/journald.conf.d/volatile.conf"
```

### Writing safely from your own code

Now that the card is written to, `state_store.py` matters. Write the file only when the setpoint actually changes, not on every thermostat cycle. Also write it atomically, so a power cut leaves either the old file or the new one, never half a file:

```python
import json, os
from pathlib import Path

class StateStore:
    def __init__(self, path: Path):
        self.path = path

    def load(self) -> dict:
        try:
            return json.loads(self.path.read_text())
        except (FileNotFoundError, json.JSONDecodeError):
            return {}                      # fall back to the defaults from config.yaml

    def save(self, state: dict) -> None:
        tmp = self.path.with_suffix(".tmp")
        with open(tmp, "w") as f:
            json.dump(state, f)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, self.path)         # atomic swap
```

### Protection against power cuts

- **Automatic repair at boot:** Raspberry Pi OS already has `fsck.repair=yes` in `cmdline.txt`. Together with ext4's journal, that fixes most damage from an unclean shutdown.
- **Fewer writes:** logs stay in RAM, and Zigbee2MQTT logs to the console only. Optionally, also add `access_log off;` to the `server` block in `deploy/nginx-camper.conf`.
- **A high-endurance SD card.** This is the biggest single improvement over a regular card.
- **Power from the leisure battery,** not through the main switch, so the Pi rarely loses power suddenly. It draws about 6 Ah per day.
- **A spare card** flashed with the current image, kept in the camper.

The repo structure is the same as in my last answer.

---

## 14. Suggestions

**Question:** Do you have any suggestions?

Yes. Most are about safety and the camper's power, plus a few that will make development much faster. In order of priority:

### Safety

**1. Keep the relays off from the first second of boot.** Until the controller starts (and during every restart), the relay pins are unconfigured inputs, and some relay boards switch on when their input floats. Let the Pi's firmware drive the pins to "off" immediately at power-on:

```bash
# image/stage-camper/01-system/01-run.sh
# Active-low relay boards: "dh" (drive high) = off. Use "dl" for active-high boards.
echo "gpio=17,22,27=op,dh" >> "${ROOTFS_DIR}/boot/firmware/config.txt"
```

Also add a pull resistor on each relay input, or pick a relay board that stays off when its input is disconnected. That keeps the relays off while the controller restarts too.

**2. Two extra boiler guards in software.** The boiler's own thermal cutoff stays the real protection, but two common failures are easy to catch:
- **The sensor came loose from the tank.** It then measures air, never reaches the setpoint, and the heater keeps running. Catch this with a maximum heating time.
- **The boiler is empty** (drained for winter, or the frost valve opened). The temperature then rises much faster than with water in it. Catch this with a maximum rise rate.

```python
# devices/boiler.py, a sketch inside tick() while the relay is on
if now - self.heating_since > self.max_heating_s:
    self.fault("Heating too long: is the sensor still on the tank?")
elif (temp - self.last_temp) / (now - self.last_time) * 60 > self.max_rise_per_min:
    self.fault("Temperature rising too fast: is the boiler empty?")
```

`fault()` turns the relay off and keeps it off until you reset it from the dashboard. It also publishes the reason on `camper/boiler/fault`. A full small boiler warms up roughly 1 °C per minute. Put the limits (for example 90 minutes and 5 °C/min) in `config.yaml` and tune them on your boiler.

**3. Electric boiler only on shore power.** If the element runs on 230 V and the camper has an inverter, the boiler can drain the leisure battery in a few hours. A 660 W element draws about 55 A at 12 V. Detect shore power, either with a 230 V relay whose contact goes to a GPIO input or through the battery monitor below. The controller then refuses "boiler on" without it.

### Power

**4. A good 12 V → 5 V supply.** Low voltage is the most common cause of SD card corruption on a Pi, more common than power cuts. Use a buck converter rated 5.1 V / 3 A or more; cheap car USB adapters aren't enough. Check it with `vcgencmd get_throttled`, which should print `throttled=0x0`. Have the controller publish that value so the dashboard can warn you.

**5. Battery monitoring.** For a camper, the most useful number on the dashboard is the leisure battery. If you have a Victron shunt, BMV or MPPT, connect it to the Pi with a VE.Direct-USB cable. A small service can then publish state of charge, current and solar yield to `camper/battery/...`. The controller can use the same data to switch off loads when the battery gets low.

### Visibility

**6. System health on the dashboard.** When something's wrong in the camper, the dashboard is where you'll look first. Besides whether the controller is online, show:
- Zigbee2MQTT status (`zigbee2mqtt/bridge/state`);
- each sensor's battery level and when it last reported (set `advanced.last_seen: ISO_8601` in the Zigbee2MQTT config);
- whether the Pi has had low voltage;
- the image version: write `git describe` into `/etc/camper-release` in `build.sh` and publish it.

**7. Alerts on your phone.** Through the 4G router, send a push notification (for example with ntfy) for:
- frost: inside temperature below 3 °C means the water pipes can freeze;
- low battery;
- a boiler fault;
- a sensor that stopped reporting.

This is especially useful while the camper is in winter storage.

### Development speed

**8. A local dev setup.** An image build takes up to an hour. Instead, put a `docker-compose.yml` in a `dev/` folder that runs:
- Mosquitto;
- the controller with fake hardware (your test fakes, or `GPIOZERO_PIN_FACTORY=mock`);
- a small script that publishes fake Zigbee sensor messages;
- nginx serving `dashboard/`.

Then you can develop everything on your laptop.

**9. A push script for the real Pi.** A `deploy/push.sh`, run from WSL, copies `controller/` and `dashboard/` to the Pi and restarts the services. That takes seconds instead of a rebuild. Build a new image only for releases.

**10. Continuous integration on GitHub Actions.** Run pytest and ruff for the controller, and shellcheck for the image scripts, since mistakes there only show up after a long build. Also build the image when you push a version tag, so every release is a downloadable `.img.xz`.

### Smaller items
- **Clock:** the Pi 4 has no real-time clock. While the router is online, the clock is set over the internet. If you want schedules that also work offline (for example hot water at 07:00), add a DS3231 RTC module.
- **Heat:** a camper can get hotter than 50 °C inside in summer. A passive aluminium heatsink case keeps the Pi from slowing itself down.

I'd start with 1–4: they're cheap, and they protect the boiler, the battery and the SD card.

**Question asked:** which suggestions to work out in detail next?
**Answer:** "how does the file "secrets.example.env" look like?"

---

## 15. secrets.example.env

Here's the complete file, with all the additions from the Wi-Fi and Zigbee changes combined:

```bash
# image/secrets.example.env
#
# Copy to secrets.env (gitignored) and replace every REPLACE_ME:
#   cp secrets.example.env secrets.env
#
# build.sh sources this file and appends it to pi-gen's config, so it must be valid bash.
# Put single quotes around values with spaces or special characters.
# Save it with LF line endings, not Windows CRLF.

# --- Login (used by pi-gen) -------------------------------------------------
# Password for camper-admin, used for console login and sudo.
# SSH accepts only the key below (PUBKEY_ONLY_SSH=1 in image/config).
FIRST_USER_PASS='REPLACE_ME'

# The contents of your public key file, e.g. ~/.ssh/id_ed25519.pub.
# Create a key pair with: ssh-keygen -t ed25519
PUBKEY_SSH_FIRST_USER='ssh-ed25519 REPLACE_ME you@laptop'

# --- Wi-Fi: the camper's router (filled into camper-wifi.nmconnection) -----
WIFI_SSID='REPLACE_ME'
# 8 to 63 characters
WIFI_PSK='REPLACE_ME'

# --- Zigbee network (filled into zigbee2mqtt/configuration.yaml) ------------
# Generate once, then never change: the paired sensors only know this network,
# so changing any value means pairing every sensor again.
# This prints three lines you can paste over the ones below:
#   python3 -c 'import secrets as s; print(f"Z2M_NETWORK_KEY=\"{list(s.token_bytes(16))}\"\nZ2M_PAN_ID={s.randbelow(0xFFFD)+1}\nZ2M_EXT_PAN_ID=\"{list(s.token_bytes(8))}\"")'
Z2M_NETWORK_KEY='REPLACE_ME'
Z2M_PAN_ID='REPLACE_ME'
Z2M_EXT_PAN_ID='REPLACE_ME'
```

A filled-in Zigbee section looks like this:

```bash
Z2M_NETWORK_KEY="[183, 42, 9, 251, 77, 160, 3, 98, 214, 55, 129, 6, 190, 31, 248, 70]"
Z2M_PAN_ID=40213
Z2M_EXT_PAN_ID="[88, 201, 14, 173, 59, 236, 120, 7]"
```

### Who uses which value

| Variable | Used by | Ends up in |
|---|---|---|
| `FIRST_USER_PASS`, `PUBKEY_SSH_FIRST_USER` | pi-gen | the `camper-admin` user and its `authorized_keys` |
| `WIFI_SSID`, `WIFI_PSK` | `envsubst` in `build.sh` | `/etc/NetworkManager/system-connections/camper-wifi.nmconnection` |
| `Z2M_NETWORK_KEY`, `Z2M_PAN_ID`, `Z2M_EXT_PAN_ID` | `envsubst` in `build.sh` | `/var/lib/zigbee2mqtt/configuration.yaml` |

The MQTT passwords aren't in this file because the first-boot script generates them on the Pi.

### Guard in `build.sh`

Two mistakes with this file are easy to make and only show up after a long build: a value you forgot to fill in, and Windows line endings. With CRLF endings, every value gets an invisible `\r` at the end, so the Wi-Fi password is wrong and the Pi never connects. Put this check above the `set -a; source secrets.env; set +a` line:

```bash
if grep -q $'\r' secrets.env; then
  echo "secrets.env has Windows line endings (CRLF); save it with LF" >&2; exit 1
fi
if grep -q REPLACE_ME secrets.env; then
  echo "secrets.env still contains REPLACE_ME; fill in every value" >&2; exit 1
fi
```

In VS Code, you switch the line endings with the "CRLF" / "LF" toggle in the status bar at the bottom right.

### Keep a copy somewhere safe

Store `secrets.env` and `image/coordinator_backup.json` in a password manager, for example. Both are gitignored, so git doesn't back them up. Without the Zigbee values you can't build an image that matches your paired sensors, and you'd have to pair every sensor again.

---

## 16. Total structure (current)

**Question:** Show me the total structure.

Here's the full structure with everything decided so far: the dashboard, the image build, Wi-Fi client mode, Zigbee2MQTT with predefined sensors, and a writable root.

```
camper-automation/
├── README.md
├── .gitignore
├── .gitattributes                         # forces LF line endings (scripts break with CRLF)
│
├── docs/
│   └── mqtt-topics.md                     # topic contract: camper/... and zigbee2mqtt/...
│
├── controller/                            # Python service: MQTT ↔ GPIO + boiler thermostat
│   ├── pyproject.toml
│   ├── src/
│   │   └── camper_controller/
│   │       ├── __init__.py
│   │       ├── __main__.py                # python -m camper_controller
│   │       ├── app.py                     # wiring: config → devices → MQTT → control loop
│   │       ├── config.py                  # load + validate the YAML
│   │       ├── mqtt_bridge.py             # topics ↔ device methods, retained state, Last Will
│   │       ├── state_store.py             # last setpoint, written atomically
│   │       ├── devices/                   # logic, no hardware imports
│   │       │   ├── __init__.py
│   │       │   ├── switch.py
│   │       │   └── boiler.py
│   │       └── hardware/                  # the only code that touches the Pi
│   │           ├── __init__.py
│   │           ├── relay.py               # wraps gpiozero OutputDevice
│   │           └── ds18b20.py             # 1-Wire temperature sensor on the boiler
│   └── tests/
│       ├── conftest.py                    # fake relay + fake sensor
│       ├── test_boiler.py
│       ├── test_switch.py
│       └── test_mqtt_bridge.py
│
├── dashboard/                             # static web app, MQTT over WebSockets
│   ├── index.html                         # switches, boiler, climate (Zigbee sensors)
│   ├── app.js                             # subscribes to camper/# and zigbee2mqtt/+
│   ├── style.css
│   ├── config.example.js                  # real config.js is generated on first boot
│   ├── config.js                          # gitignored, local copy for development
│   ├── manifest.webmanifest               # "Add to home screen"
│   └── vendor/
│       └── mqtt.min.js                    # committed, not loaded from a CDN
│
├── config/                                # configuration installed on the Pi
│   ├── controller.example.yaml            # pins, topics, boiler limits
│   ├── mosquitto/
│   │   ├── camper.conf                    # listeners on localhost: 1883 MQTT, 9001 WebSockets
│   │   └── acl                            # controller, zigbee2mqtt, dashboard (read + /set only)
│   └── zigbee2mqtt/
│       ├── configuration.yaml.in          # template: network key + PAN IDs from secrets.env
│       ├── devices.yaml                   # predefined sensors: IEEE address → friendly name
│       └── database.db                    # device list from the pairing session (after first session)
│
├── deploy/
│   ├── camper-controller.service          # systemd unit
│   ├── zigbee2mqtt.service                # systemd unit, data in /var/lib/zigbee2mqtt
│   └── nginx-camper.conf                  # serves dashboard + proxies /mqtt to Mosquitto
│
└── image/                                 # builds the SD card image
    ├── build.sh                           # checks secrets, clones pi-gen + Zigbee2MQTT, renders templates, builds
    ├── config                             # pi-gen settings: hostname, user, locale, WPA_COUNTRY
    ├── secrets.example.env                # template for secrets.env
    ├── secrets.env                        # gitignored: login, Wi-Fi, Zigbee network key
    ├── coordinator_backup.json            # gitignored: backup of the Zigbee stick (contains network key)
    ├── work/                              # gitignored: pi-gen checkout + output (*.img.xz in work/pi-gen/deploy/)
    └── stage-camper/                      # your own pi-gen stage, runs after stage2 (Lite)
        ├── prerun.sh                      # start from stage2's filesystem
        ├── EXPORT_IMAGE                   # export an image after this stage
        ├── 00-app/
        │   ├── 00-packages                # mosquitto, nginx, python3-gpiozero, nodejs, npm, …
        │   ├── 01-run.sh                  # copies apps, configs + Zigbee seed into the image
        │   └── 02-run-chroot.sh           # service users, venv, Zigbee2MQTT build, enables services
        └── 01-system/
            ├── 01-run.sh                  # Wi-Fi, 1-Wire, watchdog, logs in RAM, first-boot unit
            └── files/
                ├── camper-wifi.nmconnection.in   # template: SSID + password from secrets.env
                ├── camper-firstboot.service
                └── camper-firstboot.sh           # generates MQTT passwords on first boot
```

### `.gitignore`

```gitignore
image/work/
image/secrets.env
image/coordinator_backup.json
dashboard/config.js
.venv/
__pycache__/
*.egg-info/
```

`secrets.env` and `coordinator_backup.json` hold your Wi-Fi password and the Zigbee network key, and git doesn't back them up. Keep a copy in a password manager.

### Where each part ends up on the Pi

| In the repo | On the Pi |
|---|---|
| `controller/` | `/opt/camper-automation/controller`, installed into `/opt/camper-automation/venv` |
| `dashboard/` | `/opt/camper-automation/dashboard` (served by nginx) |
| `config/controller.example.yaml` | `/etc/camper-controller/config.yaml` |
| `config/mosquitto/camper.conf`, `acl` | `/etc/mosquitto/conf.d/camper.conf`, `/etc/mosquitto/acl` |
| `config/zigbee2mqtt/*` + `image/coordinator_backup.json` | `/var/lib/zigbee2mqtt/` |
| Zigbee2MQTT source (cloned by `build.sh` at a pinned release) | `/opt/zigbee2mqtt` |
| `deploy/*.service` | `/etc/systemd/system/` |
| `deploy/nginx-camper.conf` | `/etc/nginx/sites-available/camper` |
| `camper-wifi.nmconnection.in` | `/etc/NetworkManager/system-connections/camper-wifi.nmconnection` |
| `camper-firstboot.service` / `.sh` | `/etc/systemd/system/` and `/usr/local/sbin/` |
| *(generated on first boot)* | `/etc/mosquitto/passwd`, `/opt/camper-automation/dashboard/config.js`, `/var/lib/zigbee2mqtt/secret.yaml` |
| *(written while running)* | `/var/lib/camper-controller/state.json`, plus Zigbee2MQTT's own files in `/var/lib/zigbee2mqtt/` |

### Services running on the Pi

| Service | What it does |
|---|---|
| `mosquitto` | MQTT broker; only reachable on the Pi itself and through nginx |
| `nginx` | Dashboard on port 80, plus the `/mqtt` WebSocket connection |
| `camper-controller` | Relays and the boiler thermostat |
| `zigbee2mqtt` | Zigbee sensors → MQTT; its own web interface on `localhost:8080` (reach it with an SSH tunnel) |
| `camper-firstboot` | Runs once, on the first boot only |

---

## 17. Is something missing?

Yes. Going over the whole design, I found five problems in what I gave you, a few placeholders to fill in before the first build, and some pieces that aren't written yet.

### Problems to fix

**1. The controller can't log in to Mosquitto.** `controller.example.yaml` uses `username: camper`, but the first-boot script creates an MQTT user called `controller`.

```yaml
# config/controller.example.yaml
mqtt:
  host: localhost
  port: 1883
  username: controller     # must match the user created by camper-firstboot.sh
  password: change-me      # replaced on first boot
  base_topic: camper
```

**2. The dashboard may keep disconnecting.** By default nginx closes a proxied connection when nothing comes back for 60 seconds. That's the same as the MQTT keep-alive interval, so the dashboard can drop and reconnect.

```nginx
# deploy/nginx-camper.conf
location /mqtt {
    proxy_pass http://127.0.0.1:9001;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_read_timeout 1h;
    proxy_send_timeout 1h;
}
```

**3. `build.sh` copies everything in your working folder into the image.** That includes `.venv/`, `__pycache__/` and your local `dashboard/config.js`. Build from git instead, and stamp the version at the same time:

```bash
# image/build.sh, replaces the "mkdir -p" and "cp -r ../controller …" lines
FILES="$WORK/stage-camper/00-app/files"
mkdir -p "$FILES"
# Only committed files go into the image. Commit first; uncommitted changes are left out.
git -C .. archive HEAD controller dashboard config deploy | tar -x -C "$FILES"
git -C .. describe --always > "$FILES/camper-release"
```

The Zigbee template now comes from that extracted copy:
```bash
envsubst '${Z2M_NETWORK_KEY} ${Z2M_PAN_ID} ${Z2M_EXT_PAN_ID}' \
  < "$FILES/config/zigbee2mqtt/configuration.yaml.in" \
  > "$FILES/config/zigbee2mqtt/configuration.yaml"
```

And in `00-app/01-run.sh`:
```bash
install -m 644 files/camper-release "${ROOTFS_DIR}/etc/camper-release"
```

On the Pi, `cat /etc/camper-release` then tells you which commit is running.

**4. The 1-Wire line could end up in the wrong section of `config.txt`.** Settings below a `[cm4]` or `[cm5]` header only apply to those boards. The default file currently ends in `[all]`, but don't rely on that:

```bash
# image/stage-camper/01-system/01-run.sh
printf '\n[all]\ndtoverlay=w1-gpio,gpiopin=4\n' >> "${ROOTFS_DIR}/boot/firmware/config.txt"
```

**5. The thermostat waits for Wi-Fi.** `camper-controller.service` has `After=network-online.target`, so the controller starts late when the router is off. It only talks to Mosquitto on the Pi itself, so it should depend on Mosquitto, not the network:

```ini
# deploy/camper-controller.service, [Unit] section
Wants=mosquitto.service
After=mosquitto.service
```

### Placeholders to fill in before the first build

- **Versions in `build.sh`:** set `PI_GEN_TAG` and `Z2M_TAG` to real release tags.
- **`dashboard/vendor/mqtt.min.js`:** download a pinned version of the browser build (`dist/mqtt.min.js` from the `mqtt` npm package).
- **`config/zigbee2mqtt/configuration.yaml.in`:** set `serial.adapter` and `serial.port` for your Zigbee stick.
- **`config/controller.example.yaml`:**
  - the real GPIO pins and `active_high` setting for each relay;
  - the DS18B20 sensor ID. Alternatively, have `ds18b20.py` use the single `28-*` device in `/sys/bus/w1/devices/` when no ID is set, so the image doesn't depend on one specific sensor.
- **`image/secrets.env`:** fill in every value.

### Pieces not written yet

- **`README.md` as a runbook.** It should cover:
  - build prerequisites: WSL2, Docker, `qemu-user-static`, `binfmt-support`, `gettext-base`, git;
  - building and flashing;
  - what first boot does;
  - the pairing session;
  - updating: copy the Zigbee files off the Pi before reflashing;
  - recovery: Ethernet cable, spare card.
- **`docs/mqtt-topics.md`:** every topic with its payload, and who publishes and who subscribes. It's the contract between the controller, Zigbee2MQTT and the dashboard.
- **A check after the first boot.** Add a short checklist to the README:
  - `systemctl --failed` shows nothing;
  - `journalctl -u camper-firstboot` ends with "done";
  - `vcgencmd get_throttled` prints `0x0`;
  - the dashboard loads, a switch toggles, and the sensor values appear.
- **SSH warning after every reflash.** A new card gets new SSH host keys, so `ssh` warns that the host has changed. Run `ssh-keygen -R camper.local` once after flashing.

### Still open

- **Safety items from my earlier suggestions,** which I'd add before connecting the boiler:
  - relays off from power-on (the `gpio=` line in `config.txt`);
  - the maximum-heating-time and empty-boiler guards in `boiler.py`;
  - only allowing the electric boiler on shore power, if it has a 230 V element and the camper has an inverter.
- **An unconfirmed assumption about the boiler.** The design assumes the Pi switches the heating element through a relay and reads a DS18B20 sensor on the tank. If your boiler has its own controller (Truma, Elgena), `boiler.py` becomes much simpler: the Pi only switches the boiler on or off, or picks its mode.

---

## 18. Which OS user for the dashboard on the screen?

**Question:** The dashboard is shown on a screen so the user can interact with the camper system, turning the boiler on/off etc. Which OS user should be used for this?

Use a separate, unprivileged user, for example **`kiosk`**, that does nothing except run the browser on the screen. None of the existing users is suitable:

| User | What it's for | Why not for the screen |
|---|---|---|
| `root` | the system | can do everything |
| `camper-admin` | your SSH login, has sudo | anyone who escaped the browser at the screen would effectively have root |
| `camper` | runs the controller, in the `gpio` group | could switch relays directly, bypassing the boiler safety logic, and can read the controller's MQTT password |
| `zigbee2mqtt`, `mosquitto` | services | access to the Zigbee stick, the network key, and all MQTT passwords |
| **`kiosk`** (new) | runs the browser on the screen | no sudo, no `gpio` or `dialout` group, no password, no SSH |

The `kiosk` user can only control the camper through the dashboard, which logs in to MQTT as the `dashboard` user. Its ACL only allows publishing to `/set` topics, so the screen has exactly the same rights as a phone. Nobody ever types a password for this user; it starts automatically at boot.

### How it runs

Raspberry Pi OS Lite has no desktop. The leanest setup is **cage**, a minimal Wayland compositor that shows a single app full-screen. Chromium runs inside it in kiosk mode and opens `http://localhost/`. If Chromium exits, cage exits too, and systemd restarts both.

Because the screen connects to `localhost`, it also works when the router is off or the Wi-Fi is down.

### `deploy/camper-kiosk.service`

```ini
[Unit]
Description=Camper dashboard on the built-in screen
After=systemd-user-sessions.service nginx.service
Wants=nginx.service
Conflicts=getty@tty1.service
After=getty@tty1.service

[Service]
User=kiosk
# Full login session on tty1: logind then gives this user access to the screen and touch input.
PAMName=camper-kiosk
TTYPath=/dev/tty1
TTYReset=yes
TTYVHangup=yes
TTYVTDisallocate=yes
StandardInput=tty-fail
UtmpIdentifier=tty1
UtmpMode=user
# /run/kiosk is the kiosk user's home and lives in RAM. The browser gets a fresh
# profile on every start: no SD card writes, nothing to corrupt on a power cut.
RuntimeDirectory=kiosk
ExecStart=/usr/bin/cage -- /usr/bin/chromium \
    --kiosk --noerrdialogs --no-first-run \
    --overscroll-history-navigation=0 --disable-pinch \
    --password-store=basic --ozone-platform=wayland \
    --check-for-update-interval=31536000 \
    http://localhost/
Restart=always
RestartSec=5

[Install]
WantedBy=graphical.target
```

What the browser flags do:
- `--overscroll-history-navigation=0` stops a swipe from navigating back.
- `--disable-pinch` stops pinch-to-zoom.
- `--password-store=basic` prevents a keyring popup.
- `--check-for-update-interval=31536000` suppresses "update Chromium" notices.

### `deploy/camper-kiosk.pam` → `/etc/pam.d/camper-kiosk`

```
auth     required  pam_unix.so nullok
account  required  pam_unix.so
session  required  pam_unix.so
session  required  pam_systemd.so
```

`pam_systemd` is the line that matters. It registers a login session for `kiosk` on tty1, which is what gives cage access to the display and the touchscreen without extra groups.

### Image changes

`00-app/00-packages`, add:
```
cage
chromium
```
On images based on the older Bookworm release, the browser package is called `chromium-browser`, and so is the binary in `ExecStart`.

`00-app/01-run.sh`, add:
```bash
install -m 644 files/deploy/camper-kiosk.service "${ROOTFS_DIR}/etc/systemd/system/"
install -m 644 files/deploy/camper-kiosk.pam     "${ROOTFS_DIR}/etc/pam.d/camper-kiosk"
```

`00-app/02-run-chroot.sh`, add:
```bash
# Screen user: runs only the browser. No sudo, no gpio/dialout, no password, no SSH.
# Home is /run/kiosk, which the service creates in RAM.
useradd --home-dir /run/kiosk --no-create-home --shell /usr/sbin/nologin kiosk
systemctl enable camper-kiosk
systemctl set-default graphical.target
```

`01-system/01-run.sh`, add:
```bash
# Only your admin account may log in over SSH.
install -d "${ROOTFS_DIR}/etc/ssh/sshd_config.d"
echo "AllowUsers camper-admin" > "${ROOTFS_DIR}/etc/ssh/sshd_config.d/camper.conf"
```

### New in the structure

```
deploy/
├── camper-kiosk.service      # new
└── camper-kiosk.pam          # new → /etc/pam.d/camper-kiosk
```

`camper-kiosk` joins the list of services running on the Pi. Mosquitto, the ACL and the dashboard's MQTT user stay the same.

### Worth knowing

- **Memory:** Chromium and Zigbee2MQTT together need a Pi 4 with at least 2 GB of RAM.
- **Touch use of the dashboard:** add `user-select: none` in `style.css` and block the long-press menu in `app.js` with `document.addEventListener("contextmenu", e => e.preventDefault())`. Make buttons at least about 48 px so they're easy to hit with a finger.
- **Getting out of kiosk mode** requires a keyboard. With only a touchscreen attached there's practically no way out. Even if someone gets out, they land in the `kiosk` user, which can't do more than the dashboard already allows.
- **Screen at night:** a screen glowing in the camper at night gets annoying. Turning it off after some idle time and waking it on touch is a good next feature.

---

## 19. What is "camper-kiosk.pam"?

`camper-kiosk.pam` is a **PAM configuration file**. PAM (Pluggable Authentication Modules) is the Linux framework that programs use to log users in and set up their sessions. Every program that logs someone in (the console `login`, `sshd`, `sudo`) has its own small file in `/etc/pam.d/`, which lists the steps to run.

### Why the screen needs one

cage has to open the display and read the touchscreen. On Linux, access to those devices is handed out by **systemd-logind**, and only to a user with an active login session on that screen.

The `kiosk` user is deliberately not in the `video` or `input` groups, so without a session cage can't open the display.

This line in `camper-kiosk.service` ties the two together:

```ini
PAMName=camper-kiosk
```

It tells systemd: *before starting cage, open a login session for `kiosk` using the rules in `/etc/pam.d/camper-kiosk`*. The result is the same as if someone had logged in at the screen, but without anyone typing a password. The name after `PAMName=` must match the filename in `/etc/pam.d/`. That's why the repo file `deploy/camper-kiosk.pam` is installed without the `.pam` extension. The extension only makes the file's purpose recognizable in the repo.

### Line by line

```
auth     required  pam_unix.so nullok
account  required  pam_unix.so
session  required  pam_unix.so
session  required  pam_systemd.so
```

| Line | What it does |
|---|---|
| `auth … pam_unix.so nullok` | The password check. systemd never asks for a password when starting a service, so this line isn't used to log anyone in. It's part of the standard pattern from cage's documentation. `kiosk` has a locked password anyway. |
| `account … pam_unix.so` | Checks that the account is valid: it exists and hasn't expired. |
| `session … pam_unix.so` | Records the session opening and closing in the journal. |
| `session … pam_systemd.so` | **The line that matters.** It registers the session with logind as "a user at the screen on tty1". logind then gives that session access to the display and touch input, and creates `/run/user/<uid>`, where cage puts its Wayland socket. |

### Why not reuse the existing `login` file

`PAMName=login` would also work, and many guides use it. But `/etc/pam.d/login` is meant for a person typing at a console, so it also runs things the kiosk doesn't need, such as the message of the day and a mail check. A dedicated file contains exactly the four steps the screen needs. Its name also makes clear which service it belongs to when you look in `/etc/pam.d/`.

---

## 20. Does every user have a PAM file?

**Question:** So all users have this?

No. PAM files belong to **programs, not users**. Each way of getting into the system has one file in `/etc/pam.d/`, and that file applies to every user who comes in that way:

| File | Used by | Applies to |
|---|---|---|
| `/etc/pam.d/sshd` | the SSH server | anyone logging in over SSH |
| `/etc/pam.d/sudo` | `sudo` | anyone running `sudo` |
| `/etc/pam.d/login` | the console login prompt | anyone logging in at a keyboard and screen |
| `/etc/pam.d/camper-kiosk` | the `camper-kiosk` service (`PAMName=camper-kiosk`) | whoever that service runs as, which is only `kiosk` |

These files are already in Raspberry Pi OS. On Debian, most of them include shared building blocks such as `common-auth` and `common-session`. `camper-kiosk` is the only one you add.

### How each user in your system gets in

| User | How it starts | PAM file |
|---|---|---|
| `camper-admin` | you, over SSH, then `sudo` when needed | `sshd`, `sudo` |
| `kiosk` | the `camper-kiosk` service at boot | `camper-kiosk` |
| `camper`, `zigbee2mqtt`, `mosquitto`, `www-data` (nginx) | systemd starts their service directly | **none** |
| `root` | only through `sudo` from `camper-admin` | `sudo` |

The service users have no PAM session and don't need one. systemd simply starts the program under that user, with only that user's groups, such as `gpio` for `camper` and `dialout` for `zigbee2mqtt`. They don't log in and don't use the screen, so logind gives them nothing extra. Their locked password and `nologin` shell mean they can't log in through SSH or the console either.

`kiosk` is the exception among the unprivileged users. It does need a session, because only a user with a session at the screen gets access to the display and the touchscreen. The `camper-kiosk` file and the `PAMName=` line exist for that one case.
