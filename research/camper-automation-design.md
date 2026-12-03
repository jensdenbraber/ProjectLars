# Camper automation: design (final state)

Raspberry Pi 4 · Python controller · Mosquitto · Zigbee2MQTT · web dashboard · kiosk screen · custom SD card image

Written on 2026-12-03. This document holds only the **final version** of every decision and every file. The full discussion, including the replaced versions, is in `camper-automation-chat.md`.

**Fixes applied compared with the chat log:**
1. The controller's MQTT username is `controller`, matching the user the first-boot script creates. It was `camper`.
2. nginx keeps the `/mqtt` WebSocket open for 1 hour instead of 60 seconds, so the dashboard doesn't keep reconnecting.
3. `build.sh` copies only committed files into the image (`git archive`) and stamps the version in `/etc/camper-release`.
4. The 1-Wire line is appended to `config.txt` under an explicit `[all]` section.
5. `camper-controller.service` waits for Mosquitto instead of the network, so the thermostat starts even when Wi-Fi is down.
6. `camper-controller.service` now starts `/opt/camper-automation/venv/...`, where the image actually installs it. It pointed to `/opt/camper-controller/venv/...`. *(new, not in the chat)*
7. A dashboard checkbox now undoes its own toggle after sending the command, so it only changes when the controller confirms the new state, as the design intends. *(new, not in the chat)*

---

## 1. Overview

```
Zigbee sensors ))) USB stick ── zigbee2mqtt ─────────┐
relays + DS18B20 (boiler) ──── camper-controller ────┤
                                                     ▼
                                         Mosquitto (localhost only)
                                                     │
                                       nginx :80 (dashboard + /mqtt)
                                          │                    │
                    phones / laptops via the camper router    built-in screen (camper-kiosk)
```

| Topic | Decision |
|---|---|
| Language | Python 3 with gpiozero and paho-mqtt 2.x |
| Services | One controller service for relays and the boiler. Zigbee2MQTT runs as a separate service. Everything talks through Mosquitto. |
| Boiler | Thermostat runs locally in the controller; MQTT only sets on/off and the setpoint. Fail safe: sensor error means heater off. |
| Dashboard | Static web app, MQTT over WebSockets through nginx. Shows `/state`, sends `/set`. |
| Network | The Pi joins the camper's Wi-Fi router as a client. Reachable at `http://camper.local` or a reserved IP. |
| OS image | pi-gen: Raspberry Pi OS Lite (64-bit) plus your own `stage-camper`, flashed with Raspberry Pi Imager |
| Storage | Writable root with fewer writes: logs in RAM, atomic state file, high-endurance SD card |
| Zigbee | Zigbee2MQTT on the Pi with a USB coordinator. Predefined paired sensors are baked into the image. |
| Screen | cage + Chromium in kiosk mode, as the unprivileged user `kiosk` |
| Secrets | `secrets.env` at build time (gitignored); MQTT passwords generated on first boot |

---

## 2. Repository structure

```
camper-automation/
├── README.md                              # runbook (to write, see section 7)
├── .gitignore
├── .gitattributes                         # forces LF line endings
│
├── docs/
│   └── mqtt-topics.md                     # topic contract (contents: section 3)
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
├── dashboard/                             # static web app, no build step
│   ├── index.html
│   ├── app.js
│   ├── style.css
│   ├── config.example.js                  # for local development
│   ├── config.js                          # gitignored; generated on the Pi at first boot
│   ├── manifest.webmanifest               # "Add to home screen"
│   └── vendor/
│       └── mqtt.min.js                    # committed, pinned version, not from a CDN
│
├── config/                                # configuration installed on the Pi
│   ├── controller.example.yaml
│   ├── mosquitto/
│   │   ├── camper.conf
│   │   └── acl
│   └── zigbee2mqtt/
│       ├── configuration.yaml.in          # template: network values from secrets.env
│       ├── devices.yaml                   # predefined sensors: IEEE address → name
│       └── database.db                    # from the pairing session (after the first one)
│
├── deploy/
│   ├── camper-controller.service
│   ├── zigbee2mqtt.service
│   ├── camper-kiosk.service
│   ├── camper-kiosk.pam                   # → /etc/pam.d/camper-kiosk
│   └── nginx-camper.conf
│
└── image/                                 # builds the SD card image
    ├── build.sh
    ├── config                             # pi-gen settings
    ├── secrets.example.env
    ├── secrets.env                        # gitignored
    ├── coordinator_backup.json            # gitignored (contains the Zigbee network key)
    ├── work/                              # gitignored: pi-gen checkout + output
    └── stage-camper/
        ├── prerun.sh
        ├── EXPORT_IMAGE
        ├── 00-app/
        │   ├── 00-packages
        │   ├── 01-run.sh
        │   └── 02-run-chroot.sh
        └── 01-system/
            ├── 01-run.sh
            └── files/
                ├── camper-wifi.nmconnection.in
                ├── camper-firstboot.service
                └── camper-firstboot.sh
```

---

## 3. MQTT topics (contract)

This is the content for `docs/mqtt-topics.md`. If a topic changes, update this list, `mqtt_bridge.py` and `index.html` together.

| Topic | Payload | Published by | Retained |
|---|---|---|---|
| `camper/<switch>/set` (pump, lights, …) | `ON` / `OFF` | dashboard | no |
| `camper/<switch>/state` | `ON` / `OFF` | controller | yes |
| `camper/boiler/power/set` | `ON` / `OFF` | dashboard | no |
| `camper/boiler/power/state` | `ON` / `OFF` | controller | yes |
| `camper/boiler/setpoint/set` | number, clamped to 30–65 | dashboard | no |
| `camper/boiler/setpoint/state` | number | controller | yes |
| `camper/boiler/temperature` | number (°C), every few seconds | controller | yes |
| `camper/controller/status` | `online` / `offline` (Last Will) | controller | yes |
| `zigbee2mqtt/<name>` (living, bedroom, …) | JSON: `temperature`, `humidity`, `battery`, `linkquality` | Zigbee2MQTT | yes (`device_options.retain`) |
| `zigbee2mqtt/bridge/...` | Zigbee2MQTT internals | Zigbee2MQTT | not used by the dashboard |

---

## 4. Users, services and where everything goes

### OS users

| User | Purpose | Groups / access | How it starts |
|---|---|---|---|
| `camper-admin` | your SSH login (key only) | sudo | SSH (`AllowUsers camper-admin`) |
| `camper` | runs the controller | `gpio` | systemd service, no login |
| `zigbee2mqtt` | runs Zigbee2MQTT | `dialout` | systemd service, no login |
| `mosquitto`, `www-data` | broker, nginx | from their packages | systemd services, no login |
| `kiosk` | runs the browser on the screen | none; screen access through its PAM session | `camper-kiosk` service, PAM session on tty1 |

### Services

| Service | What it does |
|---|---|
| `mosquitto` | MQTT broker; only reachable on the Pi itself and through nginx |
| `nginx` | Dashboard on port 80, plus the `/mqtt` WebSocket |
| `camper-controller` | Relays and the boiler thermostat |
| `zigbee2mqtt` | Zigbee sensors → MQTT; web interface on `localhost:8080` (reach it with an SSH tunnel) |
| `camper-kiosk` | Dashboard full-screen on the built-in display |
| `camper-firstboot` | Runs once, on the first boot only |

### Repo → Pi

| In the repo | On the Pi |
|---|---|
| `controller/` | `/opt/camper-automation/controller`, installed into `/opt/camper-automation/venv` |
| `dashboard/` | `/opt/camper-automation/dashboard` |
| `config/controller.example.yaml` | `/etc/camper-controller/config.yaml` |
| `config/mosquitto/camper.conf`, `acl` | `/etc/mosquitto/conf.d/camper.conf`, `/etc/mosquitto/acl` |
| `config/zigbee2mqtt/*` + `image/coordinator_backup.json` | `/var/lib/zigbee2mqtt/` |
| Zigbee2MQTT source (pinned release) | `/opt/zigbee2mqtt` |
| `deploy/*.service` | `/etc/systemd/system/` |
| `deploy/camper-kiosk.pam` | `/etc/pam.d/camper-kiosk` |
| `deploy/nginx-camper.conf` | `/etc/nginx/sites-available/camper` |
| `camper-wifi.nmconnection.in` | `/etc/NetworkManager/system-connections/camper-wifi.nmconnection` |
| `camper-firstboot.service` / `.sh` | `/etc/systemd/system/`, `/usr/local/sbin/` |
| *(build)* | `/etc/camper-release` (git version) |
| *(generated on first boot)* | `/etc/mosquitto/passwd`, `/opt/camper-automation/dashboard/config.js`, `/var/lib/zigbee2mqtt/secret.yaml` |
| *(written while running)* | `/var/lib/camper-controller/state.json`, Zigbee2MQTT's own files in `/var/lib/zigbee2mqtt/` |

---

## 5. Files

### 5.1 Repo root

`.gitattributes`
```
* text=auto eol=lf
```

`.gitignore`
```gitignore
image/work/
image/secrets.env
image/coordinator_backup.json
dashboard/config.js
.venv/
__pycache__/
*.egg-info/
```

pi-gen only runs scripts that are marked executable. Mark them once in git:
```bash
git update-index --chmod=+x image/build.sh image/stage-camper/prerun.sh image/stage-camper/*/*.sh image/stage-camper/01-system/files/camper-firstboot.sh
```

### 5.2 Controller

`controller/pyproject.toml`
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

What the modules that aren't written yet need to do:

- **`app.py` (`main`):**
  - read `--config`, load it with `config.py`, create the hardware and devices, and switch every output **off** at start;
  - restore the setpoint from `StateStore("/var/lib/camper-controller/state.json")`;
  - MQTT: client ID `camper-controller`, username and password from the config, and a Last Will of `offline` (retained) on `camper/controller/status`;
  - use `connect_async()` + `loop_start()`, not `connect()`, so the thermostat runs even when the broker isn't up yet;
  - main loop every ~5 seconds: `boiler.tick()`, then publish the temperature and the states (retained).
- **`mqtt_bridge.py`:**
  - on connect: publish `online` (retained) and subscribe to `camper/+/set` and `camper/+/+/set`;
  - on a command: apply it and publish the matching `/state` (retained);
  - ignore payloads it doesn't recognise, and anything that isn't a number for the setpoint;
  - save the setpoint only when it actually changes.
- **`hardware/relay.py`:** wraps `gpiozero.OutputDevice(pin, active_high=…, initial_value=False)`.
- **`hardware/ds18b20.py`:** reads the sensor under `/sys/bus/w1/devices/`. It returns `None` on any failure. If no ID is configured, it uses the single `28-*` device (see open items).

`controller/src/camper_controller/devices/boiler.py`
```python
class Boiler:
    """Thermostat. Runs locally; MQTT only changes `enabled` and the setpoint."""

    def __init__(self, relay, sensor, setpoint=55, min_setpoint=30, max_setpoint=65,
                 hysteresis=2, max_temp=70):
        self.relay, self.sensor = relay, sensor
        self.enabled = False
        self.min_setpoint, self.max_setpoint = min_setpoint, max_setpoint
        self.hysteresis, self.max_temp = hysteresis, max_temp
        self.set_setpoint(setpoint)

    def set_setpoint(self, value):
        # Never trust the payload: clamp to the configured range.
        self.setpoint = max(self.min_setpoint, min(self.max_setpoint, float(value)))

    def tick(self):
        temp = self.sensor.read()          # DS18B20; None on failure
        if not self.enabled or temp is None or temp >= self.max_temp:
            self.relay.off()               # fail safe: sensor error means heater off
        elif temp < self.setpoint - self.hysteresis:
            self.relay.on()
        elif temp >= self.setpoint:
            self.relay.off()
        return temp
```

`controller/src/camper_controller/state_store.py`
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
        os.replace(tmp, self.path)         # atomic: old or new file, never half a file
```

`controller/tests/test_boiler.py` (example)
```python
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

### 5.3 Dashboard

`dashboard/index.html`
```html
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Camper</title>
  <link rel="manifest" href="manifest.webmanifest">
  <link rel="stylesheet" href="style.css">
</head>
<body>
  <div id="offline" hidden>Controller offline</div>

  <h2>Switches</h2>
  <label>Pump <input type="checkbox" data-set="camper/pump/set" data-state="camper/pump/state"></label>
  <label>Lights <input type="checkbox" data-set="camper/lights/set" data-state="camper/lights/state"></label>

  <h2>Boiler</h2>
  <label>Boiler <input type="checkbox" data-set="camper/boiler/power/set" data-state="camper/boiler/power/state"></label>
  <label>Setpoint <input type="number" min="30" max="65" data-set="camper/boiler/setpoint/set" data-state="camper/boiler/setpoint/state"> °C</label>
  <p>Water: <span data-state="camper/boiler/temperature"></span> °C</p>

  <h2>Climate</h2>
  <p>Living: <span data-state="zigbee2mqtt/living" data-field="temperature"></span> °C ·
     <span data-state="zigbee2mqtt/living" data-field="humidity"></span> %</p>
  <p>Bedroom: <span data-state="zigbee2mqtt/bedroom" data-field="temperature"></span> °C ·
     <span data-state="zigbee2mqtt/bedroom" data-field="humidity"></span> %</p>

  <!-- config.js before app.js: app.js uses CONFIG -->
  <script src="vendor/mqtt.min.js"></script>
  <script src="config.js"></script>
  <script src="app.js"></script>
</body>
</html>
```

`dashboard/app.js`
```js
// Connects to Mosquitto through nginx (/mqtt). CONFIG comes from config.js.
const client = mqtt.connect(`ws://${location.host}/mqtt`, CONFIG);

client.on("connect", () => client.subscribe(["camper/#", "zigbee2mqtt/+"]));

// Show states: the UI follows /state messages, not clicks.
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

// Send commands.
document.querySelectorAll("[data-set]").forEach(el =>
  el.addEventListener("change", () => {
    if (el.type === "checkbox") {
      client.publish(el.dataset.set, el.checked ? "ON" : "OFF");
      el.checked = !el.checked;   // undo the local toggle; the /state message sets it
    } else {
      client.publish(el.dataset.set, el.value);
    }
  }));

// Touchscreen: no long-press menu.
document.addEventListener("contextmenu", e => e.preventDefault());
```

`dashboard/config.example.js` (local development only; on the Pi, first boot writes `config.js`)
```js
const CONFIG = { username: "dashboard", password: "change-me" };
```

- **`style.css`:** add `user-select: none` for the touchscreen, and make buttons at least about 48 px.
- **`vendor/mqtt.min.js`:** the browser build (`dist/mqtt.min.js`) of a pinned version of the `mqtt` npm package.

### 5.4 Configuration

`config/controller.example.yaml`
```yaml
mqtt:
  host: localhost
  port: 1883
  username: controller     # must match the MQTT user created by camper-firstboot.sh
  password: change-me      # replaced on first boot
  base_topic: camper

switches:
  pump:   { pin: 17, active_high: false }
  lights: { pin: 27, active_high: false }

boiler:
  relay_pin: 22
  sensor_id: 28-0123456789ab   # placeholder: your DS18B20's ID (GPIO4 is reserved for 1-Wire)
  setpoint: 55
  min_setpoint: 30
  max_setpoint: 65
  hysteresis: 2
  max_temp: 70
```

`config/mosquitto/camper.conf`
```conf
listener 1883 127.0.0.1
listener 9001 127.0.0.1
protocol websockets
allow_anonymous false
password_file /etc/mosquitto/passwd
acl_file /etc/mosquitto/acl
```

`config/mosquitto/acl`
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

`config/zigbee2mqtt/configuration.yaml.in`
```yaml
# Installed as /var/lib/zigbee2mqtt/configuration.yaml; build.sh fills in the ${...} values from secrets.env.
# Zigbee2MQTT writes to this file itself, so the copy on the Pi drifts from this one. That's expected.

homeassistant:
  enabled: false

# Device names live in a separate file, so the predefined sensors can be versioned.
devices: devices.yaml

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
  # Fixed, not GENERATE: the predefined sensors were paired with exactly these values.
  # Changing any of them (or the channel) means pairing every sensor again.
  # Pick a channel that doesn't overlap your router's 2.4 GHz Wi-Fi channel.
  channel: 25
  network_key: ${Z2M_NETWORK_KEY}
  pan_id: ${Z2M_PAN_ID}
  ext_pan_id: ${Z2M_EXT_PAN_ID}
  log_output:
    - console                        # to the journal (in RAM), no log files on the card

device_options:
  # Retained, so a freshly opened dashboard shows the last values right away.
  retain: true

availability:
  enabled: true
```

`config/zigbee2mqtt/devices.yaml` (before the first pairing session it contains only `{}`)
```yaml
# Written by Zigbee2MQTT when you rename a device; copied back from the Pi after pairing.
# The names must match the topics in dashboard/index.html (zigbee2mqtt/<name>).
'0x00158d0008a1b2c3':
  friendly_name: living
'0x00158d0008a1b2c4':
  friendly_name: bedroom
```

`config/zigbee2mqtt/database.db`: copied from the Pi after a pairing session (section 6). It's plain JSON lines with no keys, so it goes into git.

### 5.5 Deploy

`deploy/camper-controller.service`
```ini
[Unit]
Description=Camper controller (MQTT <-> GPIO)
Wants=mosquitto.service
After=mosquitto.service

[Service]
User=camper
SupplementaryGroups=gpio
ExecStart=/opt/camper-automation/venv/bin/camper-controller --config /etc/camper-controller/config.yaml
Restart=always
RestartSec=5
StateDirectory=camper-controller

[Install]
WantedBy=multi-user.target
```

`deploy/zigbee2mqtt.service`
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

`deploy/nginx-camper.conf`
```nginx
server {
    listen 80;
    root /opt/camper-automation/dashboard;
    index index.html;
    access_log off;                       # fewer SD card writes

    location /mqtt {
        proxy_pass http://127.0.0.1:9001;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        # nginx's default 60 s equals the MQTT keep-alive; without this the dashboard keeps reconnecting.
        proxy_read_timeout 1h;
        proxy_send_timeout 1h;
    }
}
```

`deploy/camper-kiosk.service`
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
# /run/kiosk is the kiosk user's home and lives in RAM: a fresh browser profile on every start,
# no SD card writes, nothing to corrupt on a power cut.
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

`deploy/camper-kiosk.pam` (installed as `/etc/pam.d/camper-kiosk`; the name must match `PAMName=`)
```
auth     required  pam_unix.so nullok
account  required  pam_unix.so
session  required  pam_unix.so
session  required  pam_systemd.so
```

### 5.6 Image

`image/build.sh`
```bash
#!/usr/bin/env bash
# Builds the camper SD card image. Run from WSL2 (Ubuntu) with Docker.
set -euo pipefail
cd "$(dirname "$0")"

PI_GEN_TAG="<newest *-arm64 tag from github.com/RPi-Distro/pi-gen/tags>"
Z2M_TAG="<latest release tag from github.com/Koenkk/zigbee2mqtt/releases>"
WORK=work/pi-gen
FILES="$WORK/stage-camper/00-app/files"

# --- Check secrets.env before spending an hour on a build ---
if grep -q $'\r' secrets.env; then
  echo "secrets.env has Windows line endings (CRLF); save it with LF" >&2; exit 1
fi
if grep -q REPLACE_ME secrets.env; then
  echo "secrets.env still contains REPLACE_ME; fill in every value" >&2; exit 1
fi
set -a; source secrets.env; set +a

# --- Fresh pi-gen checkout with our stage ---
docker rm -v pigen_work 2>/dev/null || true        # leftover from a failed build
rm -rf "$WORK"
git clone --depth 1 --branch "$PI_GEN_TAG" https://github.com/RPi-Distro/pi-gen.git "$WORK"
touch "$WORK/stage2/SKIP_IMAGES"                    # don't export plain Lite, only ours
cp -r stage-camper "$WORK/"

# --- App files: only committed files (commit first!), plus a version stamp ---
mkdir -p "$FILES"
git -C .. archive HEAD controller dashboard config deploy | tar -x -C "$FILES"
git -C .. describe --always > "$FILES/camper-release"

# --- Zigbee2MQTT source at a pinned release ---
git clone --depth 1 --branch "$Z2M_TAG" https://github.com/Koenkk/zigbee2mqtt.git "$FILES/zigbee2mqtt"

# --- Templates filled in from secrets.env ---
envsubst '${WIFI_SSID} ${WIFI_PSK}' \
  < stage-camper/01-system/files/camper-wifi.nmconnection.in \
  > "$WORK/stage-camper/01-system/files/camper-wifi.nmconnection"
envsubst '${Z2M_NETWORK_KEY} ${Z2M_PAN_ID} ${Z2M_EXT_PAN_ID}' \
  < "$FILES/config/zigbee2mqtt/configuration.yaml.in" \
  > "$FILES/config/zigbee2mqtt/configuration.yaml"
if [ -f coordinator_backup.json ]; then
  cp coordinator_backup.json "$FILES/config/zigbee2mqtt/"
fi

# --- pi-gen settings + build ---
cat config secrets.env > "$WORK/config"
(cd "$WORK" && ./build-docker.sh)
# Result: image/work/pi-gen/deploy/*-camper.img.xz
```

`image/config`
```bash
IMG_NAME=camper
TARGET_HOSTNAME=camper
FIRST_USER_NAME=camper-admin          # your SSH login, separate from the service users
DISABLE_FIRST_BOOT_USER_RENAME=1      # no setup wizard
ENABLE_SSH=1
PUBKEY_ONLY_SSH=1
LOCALE_DEFAULT=en_GB.UTF-8
TIMEZONE_DEFAULT=Europe/Amsterdam
WPA_COUNTRY=NL                        # Wi-Fi stays blocked until a country is set
STAGE_LIST="stage0 stage1 stage2 stage-camper"
DEPLOY_COMPRESSION=xz
```

`image/secrets.example.env`
```bash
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

`image/stage-camper/prerun.sh`
```bash
#!/bin/bash -e
if [ ! -d "${ROOTFS_DIR}" ]; then copy_previous; fi
```

`image/stage-camper/EXPORT_IMAGE`
```bash
IMG_SUFFIX="-camper"
```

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
cage
chromium
```
On images based on the older Bookworm release, the browser package is `chromium-browser`, and so is the binary in `camper-kiosk.service`.

`image/stage-camper/00-app/01-run.sh`
```bash
#!/bin/bash -e
# Runs on the build host: copies the apps and their configs into the image.

APP="${ROOTFS_DIR}/opt/camper-automation"
install -d "$APP"
cp -r files/controller files/dashboard "$APP/"
cp -r files/zigbee2mqtt "${ROOTFS_DIR}/opt/zigbee2mqtt"
install -m 644 files/camper-release "${ROOTFS_DIR}/etc/camper-release"

install -m 644 files/deploy/camper-controller.service  "${ROOTFS_DIR}/etc/systemd/system/"
install -m 644 files/deploy/zigbee2mqtt.service        "${ROOTFS_DIR}/etc/systemd/system/"
install -m 644 files/deploy/camper-kiosk.service       "${ROOTFS_DIR}/etc/systemd/system/"
install -m 644 files/deploy/camper-kiosk.pam           "${ROOTFS_DIR}/etc/pam.d/camper-kiosk"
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

# Screen user: runs only the browser. No sudo, no gpio/dialout, no password, no SSH.
# Home is /run/kiosk, which the service creates in RAM.
useradd --home-dir /run/kiosk --no-create-home --shell /usr/sbin/nologin kiosk

# Controller
python3 -m venv --system-site-packages /opt/camper-automation/venv
/opt/camper-automation/venv/bin/pip install /opt/camper-automation/controller

# Zigbee2MQTT: build now, not on first start
npm install -g pnpm
(cd /opt/zigbee2mqtt && pnpm install --frozen-lockfile && pnpm run build)

# nginx: serve the dashboard instead of the default site
rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/camper /etc/nginx/sites-enabled/camper

systemctl enable mosquitto nginx camper-controller zigbee2mqtt camper-kiosk
systemctl set-default graphical.target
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

# 1-Wire temperature sensor on GPIO4 (so don't use GPIO4 for a relay).
# Under an explicit [all]: lines below a [cm4]/[cm5] header only apply to those boards.
printf '\n[all]\ndtoverlay=w1-gpio,gpiopin=4\n' >> "${ROOTFS_DIR}/boot/firmware/config.txt"

# Hardware watchdog: reboot if the Pi hangs
install -d "${ROOTFS_DIR}/etc/systemd/system.conf.d"
printf '[Manager]\nRuntimeWatchdogSec=15\n' > "${ROOTFS_DIR}/etc/systemd/system.conf.d/watchdog.conf"

# Logs in RAM only: fewer SD card writes. Logs are gone after a reboot.
install -d "${ROOTFS_DIR}/etc/systemd/journald.conf.d"
printf '[Journal]\nStorage=volatile\nRuntimeMaxUse=32M\n' \
  > "${ROOTFS_DIR}/etc/systemd/journald.conf.d/volatile.conf"

# Only your admin account may log in over SSH.
install -d "${ROOTFS_DIR}/etc/ssh/sshd_config.d"
echo "AllowUsers camper-admin" > "${ROOTFS_DIR}/etc/ssh/sshd_config.d/camper.conf"
```

`image/stage-camper/01-system/files/camper-wifi.nmconnection.in`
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
For a WPA3-only router, use `key-mgmt=sae`. For a fixed address instead of a DHCP reservation on the router, use `method=manual`, `address1=192.168.8.50/24,192.168.8.1`, `dns=192.168.8.1;`.

`image/stage-camper/01-system/files/camper-firstboot.service`
```ini
[Unit]
Description=Camper first boot: generate MQTT passwords
# Runs only until the script has finished successfully once.
ConditionPathExists=!/var/lib/camper-firstboot/done
# Services that use the generated passwords wait until this one is finished.
Before=mosquitto.service camper-controller.service nginx.service zigbee2mqtt.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/camper-firstboot.sh
StateDirectory=camper-firstboot

[Install]
WantedBy=multi-user.target
```

`image/stage-camper/01-system/files/camper-firstboot.sh`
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

echo "Writing Zigbee2MQTT secret"
printf 'password: %s\n' "$Z2M_PW" > "$Z2M_SECRET"
chown zigbee2mqtt:zigbee2mqtt "$Z2M_SECRET"
chmod 600 "$Z2M_SECRET"

mkdir -p "$(dirname "$DONE")"
touch "$DONE"
echo "First boot setup done"
```

---

## 6. Workflows

### Building an image
1. In WSL2 (Ubuntu), install Docker and `sudo apt install qemu-user-static binfmt-support gettext-base git`. Clone the repo inside WSL (e.g. `~/camper-automation`), not under `/mnt/c`: builds are faster there, and file permissions behave like Linux.
2. Create the secrets file once with `cp image/secrets.example.env image/secrets.env` and fill in every value.
3. **Commit your changes.** The image only contains committed files.
4. Run `image/build.sh` (30–60+ minutes). The result is `image/work/pi-gen/deploy/*-camper.img.xz`.

### Flashing and first boot
1. Raspberry Pi Imager → *Choose OS* → *Use custom* → pick the `.img.xz`. Answer **No** to OS customisation.
2. The first boot reboots once to grow the partition. `camper-firstboot` then generates the MQTT passwords, and all services start.
3. Open the dashboard at `http://camper.local`, or at the IP you reserved on the router.
4. After every reflash, run `ssh-keygen -R camper.local`, because the card has new SSH host keys.

### Checks after the first boot
- `systemctl --failed` shows nothing.
- `journalctl -u camper-firstboot` ends with "First boot setup done".
- `vcgencmd get_throttled` prints `throttled=0x0`.
- `cat /etc/camper-release` shows the expected commit.
- The dashboard loads (on a phone and on the screen), a switch toggles, and the sensor values appear.

### Pairing session (once, and again whenever you add a sensor)
1. Boot the Pi with the coordinator stick.
2. Open the frontend: `ssh -L 8080:localhost:8080 camper-admin@camper.local`, then `http://localhost:8080`.
3. Click *Permit join*, press the sensor's pairing button, and rename the sensor to the name the dashboard uses (no spaces or slashes).
4. Copy the files off the Pi:
   ```bash
   ssh camper-admin@camper.local \
     'sudo systemctl stop zigbee2mqtt && sudo tar czf - -C /var/lib/zigbee2mqtt database.db devices.yaml coordinator_backup.json' \
     > z2m-seed.tgz
   ```
5. Put `database.db` and `devices.yaml` in `config/zigbee2mqtt/` and commit them. Put `coordinator_backup.json` in `image/`; it's gitignored. Then restart Zigbee2MQTT or reboot.
6. Rebuild, so every new card has these sensors.

### Updating
1. If sensors were added or renamed, do step 4 of the pairing session first. The copied files also serve as your Zigbee backup.
2. Rebuild, flash to a **second** card, and swap it in. Keep the old card as a fallback.
3. The new card starts from the image: the last setpoint and any Wi-Fi changes made with `nmcli` are not carried over. Keep `secrets.env` current.

### Recovery
- **Wi-Fi doesn't connect:** plug an Ethernet cable from the Pi into the router. The wired port gets an address automatically, so you can still SSH in.
- **Broken card:** use the spare card. Keep `secrets.env` and `coordinator_backup.json` in a password manager.
- **New or reset Zigbee stick:** Zigbee2MQTT restores the network from `coordinator_backup.json` (zstack and ember sticks). Some sensors may still need pairing again.

### Hardware notes
- Raspberry Pi 4 with **at least 2 GB RAM**, a **high-endurance SD card**, and a good 12 V → 5.1 V / 3 A supply. Power it straight from the leisure battery (about 6 Ah per day).
- Put the Zigbee stick on a USB extension cable in a black USB 2.0 port. The blue USB 3 ports interfere with 2.4 GHz.
- GPIO4 is reserved for the DS18B20 (1-Wire).
- Keep the boiler's own thermal cutoff, and use a relay rated for the element's load. 230 V is mains wiring.

---

## 7. Open items

**Placeholders to fill in before the first build**
- `PI_GEN_TAG` and `Z2M_TAG` in `build.sh`.
- `dashboard/vendor/mqtt.min.js` (pinned version).
- `serial.port` and `serial.adapter` in `configuration.yaml.in`.
- The real GPIO pins and `active_high` per relay in `controller.example.yaml`.
- The DS18B20 ID. Alternatively, have `ds18b20.py` auto-detect the single `28-*` device.
- `image/secrets.env`.

**Not written yet**
- Controller: `app.py`, `config.py`, `mqtt_bridge.py`, `devices/switch.py`, `hardware/relay.py`, `hardware/ds18b20.py`, and the tests (requirements in section 5.2).
- Dashboard: `style.css`, `manifest.webmanifest`.
- `README.md` as a runbook (take section 6) and `docs/mqtt-topics.md` (take section 3).

**Safety: do these before connecting the boiler**
- Relays off from power-on: add `gpio=17,22,27=op,dh` under `[all]` in `config.txt` (`dl` for active-high boards), plus a pull resistor on each relay input.
- A maximum heating time ("is the sensor still on the tank?") and a maximum temperature rise per minute ("is the boiler empty?") in `boiler.py`. Either one latches a fault, published on `camper/boiler/fault`, that you reset from the dashboard.
- If the boiler has a 230 V element and the camper has an inverter: only allow it on shore power.

**Unconfirmed assumption**
- The design assumes the Pi switches the boiler's heating element through a relay and reads a DS18B20 sensor on the tank. If the boiler has its own controller (Truma, Elgena), `boiler.py` becomes much simpler: the Pi only switches it on or off, or picks its mode.

**Suggestions not chosen yet**
- Undervoltage monitoring (`vcgencmd get_throttled` → MQTT → dashboard warning).
- Leisure battery data (Victron VE.Direct) on the dashboard, with optional load shedding.
- Phone alerts (frost, low battery, boiler fault, silent sensor), for example with ntfy.
- System health on the dashboard: Zigbee2MQTT status, sensor battery and last seen, image version.
- A local dev stack (`docker-compose` with fake hardware), a push script for fast deploys, and continuous integration (pytest, ruff, shellcheck, image build on a tag).
- A DS3231 real-time clock module for offline schedules, and turning the screen off at night.
