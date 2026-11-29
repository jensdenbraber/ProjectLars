# Updating Lars's software without a laptop

Research for [Updating Lars's software without a laptop](https://github.com/jensdenbraber/ProjectLars/issues/115), on the map [Gap inventory for Lars](https://github.com/jensdenbraber/ProjectLars/issues/109). It maps options and rough effort for [Verdicts: next, later or never](https://github.com/jensdenbraber/ProjectLars/issues/116). It designs nothing and picks no winner.

**Checked:** 2026-11-29. Versions, dates and line numbers are as of that day. Source links point at fixed tags or commits where the source has them.

**Method:**

- Read `jensdenbraber/ProjectLars.Devices` at [`412dfdb`](https://github.com/jensdenbraber/ProjectLars.Devices/tree/412dfdb3df96e52582926908de964211192081ce), its only commit on `main` since 2021-11-01.
- Read the ESP8266 Arduino core's docs and source at tag [`3.1.2`](https://github.com/esp8266/Arduino/tree/3.1.2), arduino-cli at [`v1.6.0`](https://github.com/arduino/arduino-cli/tree/v1.6.0), and the official docs of ESPHome, Tasmota, GitHub, systemd, NetworkManager, Raspberry Pi, Vite and Podman.
- **Compiled the committed sketch and four throwaway variants** locally with arduino-cli 1.6.0, esp8266 core 3.1.2 and PubSubClient 2.8.0, for the same board the repo's CI uses (`esp8266:esp8266:d1`, default options). The variants add only the minimal calls for each OTA method. Sizes are in [What fits in flash](#what-fits-in-flash).
- Queried the GitHub API and `curl -I` for release and redirect behaviour.
- **Nothing was run on the Fresh water sensor or on the Pi in Lars.** Anything not confirmed is marked _inference_ or _not verified_ and collected under [Open gaps](#open-gaps).

**Effort scale** used below (judgement, for one person who knows the stack, in spare time): **S** = an evening to a day. **M** = a weekend to a few days. **L** = a week or more. No option needs hardware bought, but every Fresh water option needs **one USB-serial flash at the sensor** first (see [Today's sensor](#todays-fresh-water-sensor)).

## The question

- **(a)** Over-the-air updates for the Fresh water sensor (ESP8266 in `ProjectLars.Devices`, old issue [Create ota updates watertank](https://github.com/jensdenbraber/ProjectLars/issues/12)): ArduinoOTA, an HTTP pull from a GitHub Release, or a platform such as ESPHome or Tasmota. Flash-size limits, what a half-finished update does, and what building the firmware in CI takes.
- **(b)** The Pi fetching new Dashboard builds by itself when it has internet, from the GitHub Release that [Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85) decided CI makes on `v*` tags. Options for pulling when online, rolling back, and keeping the Panel working if an update is only half done.

## Answer in brief

- **Fresh water sensor:**
  - **It fits easily if the board is the 4 MB one CI builds for.** The committed firmware is 286 KB, and every OTA variant measured stays under 412 KB. With the board's default flash layout there are about 1.7 MB free for the incoming image. On a 1 MB board (such as a D1 mini Lite), each image would be capped at about 470 KB, so the HTTPS variant fits only narrowly.
  - **The core's own OTA keeps the old firmware until the new one is fully received and checked.** After the reboot, the bootloader copies the new image over the old one, and that copy is **not verified and not resumable after a power cut**. So a power cut in those seconds can leave the sensor needing a USB reflash (_inference from source_). There is no automatic rollback to the previous firmware.
  - **The cheapest options are push or upload over Lars's Wi-Fi.** ArduinoOTA can push from a laptop or from the Pi, and a web upload page lets a Phone browser upload the file. Both work with no internet. Each is about 35–38 KB of firmware and an **S** effort, after one USB flash.
  - **Pulling from GitHub on the sensor itself is M.** It needs HTTPS on a chip with about 40 KB of heap, two redirects, certificates and the time. Pulling from the Pi over plain HTTP is also **M**, and shares its Pi side with (b).
  - **ESPHome and Tasmota replace the firmware.** That's **M** and **S–M** respectively, and changes the MQTT topics the Dashboard reads. ESPHome adds a safe mode and an availability topic.
  - **Building it in CI is S–M**, with one catch. **The Wi-Fi SSID and password are compiled into the binary as plain text**, and `ProjectLars.Devices` is a public repo, so a Release built with them would publish them.
- **Dashboard builds on the Pi:**
  - **Everything a simple updater needs is already on a stock Pi OS image:** `curl`, `unzip`, Python 3.13, systemd timers and NetworkManager.
  - **The lowest-effort route is S–M.** A script on a systemd timer downloads the Release zip, checks the SHA-256 digest that GitHub now publishes for every asset, unpacks it into a new folder, and switches a symlink in one atomic rename. The Panel then always gets either the whole old build or the whole new one, and rollback is switching the symlink back, offline.
  - **Packages, containers and whole-system A/B updaters cost more (M–L).** A Debian package with an apt repo, a container with Podman auto-update (Watchtower is archived), or RAUC all do more than one folder of static files needs.
  - **Whatever the route, the Panel only shows a new build after a reload.** The HTML must not be cached, or the Panel keeps pointing at old asset files.
  - **The overlay file system wipes any update at reboot**, if it is on.

## (a) Fresh water sensor OTA

### Today's Fresh water sensor

| Fact | Source |
|---|---|
| One Arduino sketch (`.ino`), built with Arduino tooling. No PlatformIO project (`platformio.ini`) in the repo | DV [tree](https://github.com/jensdenbraber/ProjectLars.Devices/tree/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices) |
| CI compiles for FQBN `esp8266:esp8266:d1`, which the core names "LOLIN(WeMos) D1 R1". The sketch's own header says "Simple wemos D1 mini" ("LOLIN(WEMOS) D1 R2 & mini" in the core). **Which board is in Lars is not recorded** | DV [`embedded_devices.yml` L36](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/.github/workflows/embedded_devices.yml#L36), [`WaterTankLevels.ino` L2](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L2); CORE [`boards.txt` L4965, L4076](https://github.com/esp8266/Arduino/blob/3.1.2/boards.txt#L4965) |
| Libraries: `ESP8266WiFi` (part of the core) and `PubSubClient`. **No OTA code at all** | DV [`WaterTankLevels.ino` L22–L25](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L22-L25) |
| Versions are not pinned: CI installs whatever core and `PubSubClient` are current. That is core **3.1.2** (released 2023-03-20, still the latest release; the repo itself is active) and PubSubClient **2.8** (2020-05-20) | DV [`embedded_devices.yml` L57–L58](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/.github/workflows/embedded_devices.yml#L57-L58); [core releases](https://github.com/esp8266/Arduino/releases/tag/3.1.2); [PubSubClient releases](https://github.com/knolleary/pubsubclient/releases/tag/v2.8) |
| **Always awake.** `loop()` never sleeps and publishes every 5 s, so the sensor is reachable on Wi-Fi whenever it has power | DV [`WaterTankLevels.ino` L27, L155–L191](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L155-L191) |
| It already subscribes to `camper/sensors/watertanklevels/<MAC>/in` (it only switches the on-board LED). An existing channel a pull could be triggered on | DV [`WaterTankLevels.ino` L55–L77, L123–L128](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L123-L128) |
| Wi-Fi SSID and password are compile-time constants. Git holds only the placeholders `"<ssid>"` / `"<password>"`, so the real values live outside Git. The broker address `192.168.68.69:1883` is hard-coded | DV [`authorization.h` L1–L2](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/authorization.h#L1-L2), [`config.h` L4–L5](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/config.h#L4-L5) |
| **Measured: these strings sit in the compiled `.bin` as plain text** (the placeholders, the broker IP and the topic all appear verbatim in the local build) | Local compile, see [What fits in flash](#what-fits-in-flash) |
| `ProjectLars.Devices` is a **public** repo | GitHub API `repos/jensdenbraber/ProjectLars.Devices` → `visibility: public` |
| CI runs on every push, compiles only, and keeps no binary. It uses `actions/checkout@v2` and `arduino/setup-arduino-cli@v1`; current are v7.0.1 and v2.1.0. The API lists **no runs** for this workflow, so whether it still passes is unknown. The local compile with the same FQBN succeeded | DV [`embedded_devices.yml` L2, L45, L50, L62](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/.github/workflows/embedded_devices.yml#L45-L62); [checkout releases](https://github.com/actions/checkout/releases); [setup-arduino-cli releases](https://github.com/arduino/setup-arduino-cli/releases); API `actions/runs` → `total_count: 0` |
| **The first OTA-capable firmware must go on over a serial port.** "In any case, the first firmware upload has to be done over a serial port." That means one USB flash at the sensor, for every option below | CORE [`ota_updates/readme.rst` L18](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L18) |

### What fits in flash

**Flash layout.** With no board options given, arduino-cli takes the first value of each board menu ([`board.go` L99–L102](https://github.com/arduino/arduino-cli/blob/v1.6.0/internal/arduino/cores/board.go#L99-L102)). For `d1` and `d1_mini`, the first flash option is "4MB (FS:2MB OTA:~1019KB)" ([`boards.txt` L5023](https://github.com/esp8266/Arduino/blob/3.1.2/boards.txt#L5023), [L4134](https://github.com/esp8266/Arduino/blob/3.1.2/boards.txt#L4134)). `arduino-cli board details` shows the same default.

- **The layout:** in that 4 MB layout the sketch gets ~1019 KB, then ~1028 KB is empty, then a 2 MB file system starts at 2 MB ([`eagle.flash.4m2m.ld` L1–L7](https://github.com/esp8266/Arduino/blob/3.1.2/tools/sdk/ld/eagle.flash.4m2m.ld#L1-L7)).
- **Free space for an update:** it runs from the end of the running sketch up to the file system ([`Esp.cpp` L623–L628](https://github.com/esp8266/Arduino/blob/3.1.2/cores/esp8266/Esp.cpp#L623-L628)). That is about **1.7 MB** with today's sketch.
- **On a 1 MB board:** the LOLIN D1 mini has 4 MB of flash ([LOLIN](https://www.wemos.cc/en/latest/d1/d1_mini.html)). The D1 mini Lite is an ESP8285 with 1 MB ([LOLIN](https://www.wemos.cc/en/latest/d1/d1_mini_lite.html)), and its default layout is "1MB (FS:64KB OTA:~470KB)" ([`boards.txt` L4575](https://github.com/esp8266/Arduino/blob/3.1.2/boards.txt#L4575)).
- **The rule:** "The flash chip size should be large enough to hold the old sketch (currently running) and the new sketch (OTA) at the same time" ([readme L186](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L186)). The docs list a 512 KB ESP-01 as too small ([L355](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L355)).

**Measured sizes.** Compiled 2026-11-29: arduino-cli 1.6.0, core 3.1.2, PubSubClient 2.8.0, `esp8266:esp8266:d1`, default options. Each variant is the committed sketch plus only the calls named.

| Variant | `.bin` bytes | `gzip -9` bytes | Code in flash | RAM for globals (of 80,192) |
|---|---|---|---|---|
| Committed sketch, no OTA | 286,064 | 209,551 | 251,572 | 28,696 |
| + `ArduinoOTA` (`setPassword`, `begin`, `handle`) | 324,128 | 234,652 | 288,884 | 29,216 |
| + web upload page (`ESP8266WebServer` + `ESP8266HTTPUpdateServer`) | 320,880 | 232,384 | 286,040 | 29,284 |
| + HTTP pull over plain HTTP (`ESP8266httpUpdate`) | 309,328 | 225,362 | 274,516 | 29,028 |
| + HTTPS pull (`ESP8266httpUpdate` + BearSSL, `setInsecure`, redirects on) | 411,008 | 302,967 | 375,480 | 29,420 |

- The HTTPS variant skips certificate checking. A certificate store adds code and a certificate file in the file system (_not measured_).
- The core's bootloader accepts gzip-compressed images ([readme L143–L145](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L143-L145)), so the transfer is the gzip size.
- ESPHome and Tasmota builds for this sensor were **not measured**.

### How an ESP8266 OTA update is applied, and what a failure does

This is the core's own mechanism. ArduinoOTA, the web upload page and the HTTP pull all use it.

1. **Receive.** The new image is written into the free space between the running sketch and the file system ([readme L699–L705](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L699-L705)). The `Updater` "deals with writing the firmware to the flash, checking its integrity and telling the bootloader (eboot) to load the new firmware on the next boot" ([L673](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L673)). Integrity is an MD5 check ([L40](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L40)).
   - **A broken transfer or wrong checksum leaves the running firmware untouched**, because nothing is copied until the reboot (_inference from the memory view above_). ESPHome's docs state it for their pull: on an MD5 mismatch "the device will continue to use the original firmware and the new firmware is discarded" ([ESPHome](https://esphome.io/components/ota/http_request/)).
2. **Copy at reboot.** The bootloader reads a command from RTC memory and copies the new image over the old one ([`eboot.c` L228, L243](https://github.com/esp8266/Arduino/blob/3.1.2/bootloaders/eboot/eboot.c#L228-L243); `RTC_MEM` at [`eboot_command.h` L9](https://github.com/esp8266/Arduino/blob/3.1.2/cores/esp8266/eboot_command.h#L9)). The check after the copy is compiled out (`#if 0`, [`eboot.c` L247–L260](https://github.com/esp8266/Arduino/blob/3.1.2/bootloaders/eboot/eboot.c#L247-L260)). The docs say RTC user memory "might be lost after power cycling the chip" ([`libraries.rst` L80](https://github.com/esp8266/Arduino/blob/3.1.2/doc/libraries.rst?plain=1#L80)).
   - **A power cut during the copy** would lose the command, and the bootloader would then start the half-overwritten firmware (_inference from source_). Recovery is a serial flash: "you can always recover module by loading it over a serial port" ([readme L499](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L499)). How long the copy takes was not measured.
3. **No rollback.** Nothing in the core keeps or restores the previous firmware. A new firmware that boots but can't join the Wi-Fi can only be fixed by USB (_inference_).
4. **Security** is off unless added. "By default, there is no imposed security for the OTA process", and the MD5 and password schemes give "a very weak level of security" ([readme L20, L25](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L20-L25)). Signed updates (RSA-2048 + SHA-256) are built in. "Loss of the private key … means that you will not be able to OTA-update any of your devices" ([L44–L53](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L44-L53)).

### Options for the Fresh water sensor

#### ArduinoOTA push

- **How it works:** the sensor listens on port 8266 and advertises itself over mDNS ([`ArduinoOTA.h` L34, L63](https://github.com/esp8266/Arduino/blob/3.1.2/libraries/ArduinoOTA/ArduinoOTA.h#L34-L63)). `espota.py` pushes a `.bin` to it with Digest-MD5 authentication ([readme L40](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L40)).
- **Pushing from the Pi:** `espota.py` imports only the Python standard library ([`espota.py` L10–L11, L31–L38](https://github.com/esp8266/Arduino/blob/3.1.2/tools/espota.py#L10-L38)), and Pi OS ships Python 3.13.5 ([image package list](https://downloads.raspberrypi.com/raspios_arm64/images/raspios_arm64-2026-10-06/2026-10-06-raspios-trixie-arm64.info)). So the Pi, not only a laptop, could do the push (_inference: not run_).
- **Docs' intended use:** the Arduino IDE route is meant for "updating a small number of modules" on the same network ([readme L203–L209](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L203-L209)).

#### Web upload page on the sensor

- **How it works:** the `ESP8266HTTPUpdateServer` library serves an upload page. The docs' scenarios include updating "after deployment" without an update server, and "The ESP and the computer must be connected to the same network" ([readme L362–L376](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L362-L376)).
- **With a Phone:** a Phone could download the `.bin` from the Release while it has internet, then upload it on Lars's Wi-Fi. Whether Phone browsers' file pickers handle this smoothly is _not verified_.

#### HTTP pull from a GitHub Release (sensor goes to GitHub itself)

- **Redirects:** `ESP8266httpUpdate` does not follow redirects by default (`HTTPC_DISABLE_FOLLOW_REDIRECTS`, [`ESP8266httpUpdate.h` L95, L158](https://github.com/esp8266/Arduino/blob/3.1.2/libraries/ESP8266httpUpdate/src/ESP8266httpUpdate.h#L95-L158)). A GitHub asset download answered `302` to `release-assets.githubusercontent.com`, and `/releases/latest/download/<asset>` adds one more `302` first (observed with `curl -I` on 2026-11-29).
- **Size header:** an update only starts if the response has a length and it fits the free space ([`ESP8266httpUpdate.cpp` L243–L256](https://github.com/esp8266/Arduino/blob/3.1.2/libraries/ESP8266httpUpdate/src/ESP8266httpUpdate.cpp#L243-L256)).
- **TLS cost:**
  - Each connection needs ~22 KB of buffers plus a ~6 KB stack ([BearSSL docs L23–L25](https://github.com/esp8266/Arduino/blob/3.1.2/doc/esp8266wifi/bearssl-client-secure-class.rst?plain=1#L23-L25)), on a chip with "only around 40KB total heap" ([L167](https://github.com/esp8266/Arduino/blob/3.1.2/doc/esp8266wifi/bearssl-client-secure-class.rst?plain=1#L167)).
  - Checking certificates needs the current time from SNTP ([L152](https://github.com/esp8266/Arduino/blob/3.1.2/doc/esp8266wifi/bearssl-client-secure-class.rst?plain=1#L152)). The secure example syncs NTP "as required for x.509 validation" and loads CA certificates from the file system ([`httpUpdateSecure.ino` L32, L72](https://github.com/esp8266/Arduino/blob/3.1.2/libraries/ESP8266httpUpdate/examples/httpUpdateSecure/httpUpdateSecure.ino#L32-L72)).
- **Socket close:** the update "closes all other connections except the one used by the update" ([readme L506](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L506)). That would drop the MQTT session during an update (_inference_).

#### HTTP pull from the Pi (the Pi mirrors the Release)

- **How it works:** the same library over plain HTTP. The sensor sends its MAC, free space, sketch MD5 and an optional version in `x-ESP8266-*` headers. A server-side script can answer `304` when no update is needed ([`ESP8266httpUpdate.cpp` L173–L175](https://github.com/esp8266/Arduino/blob/3.1.2/libraries/ESP8266httpUpdate/src/ESP8266httpUpdate.cpp#L173-L175); [readme L534–L536, L572–L587](https://github.com/esp8266/Arduino/blob/3.1.2/doc/ota_updates/readme.rst?plain=1#L534-L587)).
- **Checksum:** a server can send the MD5 in an `x-MD5` header ([`.cpp` L228–L229](https://github.com/esp8266/Arduino/blob/3.1.2/libraries/ESP8266httpUpdate/src/ESP8266httpUpdate.cpp#L228-L229)).
- **No HTTPS needed:** the sensor never leaves Lars's Wi-Fi.

#### ESPHome

- **How it works:** the firmware becomes a YAML config built by ESPHome (latest [2026.11.1](https://github.com/esphome/esphome/releases/tag/2026.11.1)). For ESP8266 it builds on Arduino core 3.1.2. The `platformio` toolchain option is deprecated and goes away in 2027.4.0 ([ESPHome ESP8266](https://esphome.io/components/esp8266/)).
- **Three OTA paths** ([ESPHome OTA](https://esphome.io/components/ota/)):
  - **Push** (`esphome` platform), on port 8266 for ESP8266. ESP8266 uploads are always gzip-compressed ([ESPHome OTA push](https://esphome.io/components/ota/esphome/)).
  - **Web upload** (`web_server` platform).
  - **Pull** (`http_request` platform), with an MD5 check ([ESPHome http pull](https://esphome.io/components/ota/http_request/)). An `update` entity reads a JSON manifest (`version`, `ota.path`, `ota.md5`) and checks every 6 h by default ([ESPHome update](https://esphome.io/components/update/http_request/)).
- **HTTPS on ESP8266:** `verify_ssl` is "Supported on ESP32 only; must be explicitly set to false on other platforms". A 16 KB receive buffer is recommended for modern servers, and it costs RAM ([ESPHome http_request](https://esphome.io/components/http_request/)).
- **MQTT:** works without Home Assistant if the `api:` block is removed. Topics become `<prefix>/…`, with a retained `<prefix>/status` of `online` / `offline` as birth message and last will ([ESPHome MQTT](https://esphome.io/components/mqtt/)).

#### Tasmota

- **How it works:** ready-made firmware (latest [v16.0.0](https://github.com/arendst/Tasmota/releases/tag/v16.0.0)). Its ESP8266 builds use core 2.7.8, and `tasmota.bin` is for "1M+ flash" ([release notes](https://github.com/arendst/Tasmota/releases/tag/v16.0.0)).
- **The analog input:** A0 is configured as Analog or Range and rescaled with `AdcParam`. Readings arrive on `tele/<topic>/SENSOR` as `"ANALOG":{"A0":…}` ([Tasmota ADC](https://tasmota.github.io/docs/ADC/)).
- **Updates** ([Tasmota upgrading](https://tasmota.github.io/docs/Upgrading/)):
  - From the web UI (an OTA server or a file upload), or with `OtaUrl` and `Upgrade 1`.
  - The official server is `ota.tasmota.com`. An own server works over HTTP only ("https is not supported").
  - Binaries over 500 KB need the minimal build as a stepping stone.
  - The release notes warn that going from one minimal build to another "will most likely fail … and will require flashing via serial".

#### Comparison

| Option | How it works | Offline (no internet in Lars) | Failure / rollback safety | CI work needed | Rough effort |
|---|---|---|---|---|---|
| **ArduinoOTA push** | A laptop, or the Pi running `espota.py`, pushes the `.bin` over Lars's Wi-Fi. +38 KB | Works: needs only Lars's Wi-Fi and the `.bin` on the pusher | Core mechanism: a broken transfer leaves the old firmware running. A power cut during the copy after the reboot may need a USB reflash. No rollback. Password is weak; signing optional | Keep the binary (`--output-dir`), pin core and library versions, attach the `.bin` to a Release on tags. Credentials problem, see below | **S** (firmware) + **S** (push from the Pi) + **S–M** (CI) |
| **Web upload page on the sensor** | A Phone browser uploads a `.bin` it downloaded earlier. +35 KB | Works: the Phone carries the file | Same core mechanism and risks | Same as above | **S** + **S–M** (CI) |
| **HTTP pull from GitHub (sensor fetches itself)** | `ESP8266httpUpdate` over HTTPS from the Release, triggered at boot, on a timer or by an MQTT message. +125 KB | **Only when Lars's Wi-Fi has internet** | Same core mechanism. Plus HTTPS on ~40 KB heap: ~28 KB for TLS, NTP time, CA certificates or `setInsecure`. Redirects must be switched on (two hops) | Release with a stable asset name and checksum, signing advisable if certificates are skipped. Credentials problem | **M** |
| **HTTP pull from the Pi** | The Pi mirrors the firmware Release. The sensor fetches over plain HTTP on Lars's Wi-Fi, can send its version, and the Pi answers `304` or the file with `x-MD5`. +23 KB | Sensor side works offline. The Pi needs internet once per new firmware | Same core mechanism. No TLS on the sensor | As the push options, plus the Pi side, which overlaps with (b)'s updater | **M** (sensor **S**, Pi side **S–M**, shared with (b)) |
| **ESPHome** | Rewrite as YAML (ADC sensor, MQTT, OTA). Push, web upload or manifest-based pull | Push and web upload work offline. Pull needs a reachable server (could be the Pi) | Same core copy step (core 3.1.2, _inference_). Plus **safe mode** after 10 failed boots keeps Wi-Fi and OTA up ([safe mode](https://esphome.io/components/safe_mode/)). Pull keeps the old firmware on a bad MD5 | [`esphome/build-action`](https://github.com/esphome/build-action) ([v8.1.0](https://github.com/esphome/build-action/releases/tag/v8.1.0)) outputs `.ota.bin`, `.factory.bin` and `manifest.json` | **M**, including one USB flash and a Dashboard topic change |
| **Tasmota** | Flash Tasmota once, set A0 as Analog/Range with `AdcParam`. Update with `OtaUrl` or web upload | `OtaUrl` pointing at a local HTTP server (the Pi) or a Phone upload works offline. The official server needs internet | Two-step minimal build for binaries over 500 KB, and minimal-to-minimal is risky. Copy step _not verified_ | None for the firmware (official builds). Only back up its configuration | **S–M**, including one USB flash and a Dashboard topic change. Lars-specific logic then lives in Tasmota settings and rules |

### Building the firmware in CI

- **What the current workflow lacks:** it compiles but discards the output ([`embedded_devices.yml` L62](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/.github/workflows/embedded_devices.yml#L62)). arduino-cli can keep it with `--output-dir` ("Save build artifacts in this directory") or `--export-binaries` ([arduino-cli compile](https://arduino.github.io/arduino-cli/1.6/commands/arduino-cli_compile/)). Attaching it to a Release on a tag is the same step as the Dashboard's ([Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85)).
- **Credentials:** the build needs Lars's Wi-Fi SSID and password, and they end up as plain text in the `.bin` (measured).
  - Published releases "are available to everyone" ([GitHub REST: releases](https://docs.github.com/en/rest/releases/releases?apiVersion=2022-11-28#list-releases)).
  - Workflow artifacts can be downloaded by anyone with read access and are kept 90 days by default ([GitHub docs](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts)). On a public repo, that's everyone.
  - Ways around it, none designed here: keep credentials out of the binary, make the repo private (then downloads need a token), or build the credential-bearing binary on the Pi or a laptop instead of in public CI.
- **Signing:** signing in CI would mean holding the private key as an Actions secret. Secrets are not passed to workflows from forks ([GitHub docs](https://docs.github.com/en/actions/security-for-github-actions/security-guides/using-secrets-in-github-actions)).

## (b) The Pi fetching Dashboard builds

### Starting point

- **Decided, not yet built.** A `v*` tag creates a GitHub Release with the build as a zip, containing `version.json`. "The previous Release is the rollback" ([Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85)).
  - `dev` has no `dashboard/` folder yet. Today's workflow only runs `npm ci` and `npm run build` ([`dashboard.yml`](https://github.com/jensdenbraber/ProjectLars/blob/b50bc1b/.github/workflows/dashboard.yml)).
  - The repo's only Release is `testversion` from 2023-09-29 (GitHub API).
- **Builds are copied onto the Pi by hand today.** Which web server will serve them is still open in [Serving the Dashboard to the Panel and Phones](https://github.com/jensdenbraber/ProjectLars/issues/88). The facts for it are in [Serving the app and running a kiosk on a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/issues/83).
- **Whether Lars ever has internet, and how the Pi would get it, is unknown.**

### Building blocks

| Fact | Source |
|---|---|
| "The latest release is the most recent non-prerelease, non-draft release". Each asset has `name`, `size`, `browser_download_url` and a `digest` | [GitHub REST: get the latest release](https://docs.github.com/en/rest/releases/releases?apiVersion=2022-11-28#get-the-latest-release) |
| Since June 2025 GitHub computes a SHA-256 digest for every uploaded release asset. Seen on 2026-11-29 as `sha256:…` on a current release. The 2023 `testversion` asset has none (no backfill) | [GitHub changelog 2025-06-03](https://github.blog/changelog/2025-06-03-releases-now-expose-digests-for-release-assets/); API |
| `/releases/latest/download/<asset-name>` links straight to the latest release's uploaded asset, so a **stable asset name** gives a fixed URL | [GitHub docs: linking to releases](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases) |
| Unauthenticated API calls: **60 per hour per IP**. Over that, `403`/`429` | [GitHub docs: rate limits](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api) |
| The 2026-10-06 Pi OS image has `curl` 8.14.1, `wget`, `unzip`, `zip`, `7zip`, `git` 2.47.3, `rsync`, `python3` 3.13.5 with `python3-requests`, `network-manager` 1.52.1, `systemd` 257.13 and `rpi-connect` 2.13.0. It does **not** have `jq`, `unattended-upgrades`, Docker or Podman | [Image package list](https://downloads.raspberrypi.com/raspios_arm64/images/raspios_arm64-2026-10-06/2026-10-06-raspios-trixie-arm64.info) |
| systemd timers: `OnBootSec=` (after boot), `OnUnitActiveSec=` (after the last run), `Persistent=true` (stores the last trigger time on disk so missed runs catch up), `RandomizedDelaySec=` | [`systemd.timer(5)`](https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html) |
| `network-online.target` "means that the network connectivity has been reached, not that it is currently available". It does not promise internet. Network-dependent background jobs should start when connectivity exists and retry | [systemd: network online](https://systemd.io/NETWORK_ONLINE/) |
| Pi OS configures networking with NetworkManager (`nmcli`) | [Raspberry Pi docs: configuration](https://www.raspberrypi.com/documentation/computers/configuration.html) |
| NetworkManager runs scripts in `/etc/NetworkManager/dispatcher.d` on events such as `up` and `connectivity-change`. `CONNECTIVITY_STATE` can be `FULL`. Long-running scripts get killed, so they should spawn a child | [`NetworkManager-dispatcher(8)`](https://networkmanager.dev/docs/api/latest/NetworkManager-dispatcher.html) |
| Connectivity checking needs a `uri`. "If this option is blank or missing, connectivity checking is disabled", and the uri is unset by default. Whether Pi OS sets one is _not verified_ | [`NetworkManager.conf(5)`](https://networkmanager.dev/docs/api/latest/NetworkManager.conf.html) |
| `time-sync.target` is for "Services where accurate time is essential". The Pi 4 has no real-time clock, so offline its clock resumes from the last saved time | [`systemd.special(7)`](https://www.freedesktop.org/software/systemd/man/latest/systemd.special.html); [Serving the app and running a kiosk on a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/issues/83) |
| `rename()`: "If newpath already exists, it will be atomically replaced, so that there is no point at which another process attempting to access newpath will find it missing" | [`rename(2)`](https://man7.org/linux/man-pages/man2/rename.2.html) |
| ext4 `auto_da_alloc` (default on) makes the write-new-then-rename pattern safe against the "zero-length" problem after a crash | [kernel docs: ext4](https://docs.kernel.org/admin-guide/ext4.html) |
| nginx follows symlinks by default (`disable_symlinks off`). Caddy and lighttpd were not checked | [nginx docs](https://nginx.org/en/docs/http/ngx_http_core_module.html#disable_symlinks) |
| The **overlay file system**: "Any changes … aren't permanently saved and disappear when you power off or reboot". Raspberry Pi's kiosk tutorial recommends it | [Raspberry Pi docs: overlay file system](https://www.raspberrypi.com/documentation/computers/configuration.html#overlay-filesystem); [kiosk tutorial](https://www.raspberrypi.com/tutorials/how-to-use-a-raspberry-pi-in-kiosk-mode/) |
| Vite: "When a new deployment occurs, the hosting service may delete the assets from previous deployments", which breaks pages loaded before it. "make sure to set `Cache-Control: no-cache` on the HTML file, otherwise the old assets will be still referenced" | [Vite: load error handling](https://vite.dev/guide/build#load-error-handling) |
| Without caching headers, a browser may treat a file as fresh for a fraction of its age since `Last-Modified`: "A typical setting of this fraction might be 10%" | [RFC 9111 §4.2.2](https://www.rfc-editor.org/rfc/rfc9111#section-4.2.2) |
| Raspberry Pi Connect gives a remote shell "from a browser", and the screen-sharing interface works on phones. It needs internet and a Raspberry Pi ID. It's "installed by default … but it's turned off until you turn it on" | [Raspberry Pi docs: Connect](https://www.raspberrypi.com/documentation/services/connect.html) |
| `podman auto-update` "pulls down new container images and restarts containers" run as systemd units. `--rollback` (default true) goes back to the previous image if the restart fails. It runs daily from `podman-auto-update.timer` | [`podman-auto-update(1)`](https://docs.podman.io/en/latest/markdown/podman-auto-update.1.html) |
| Watchtower (Docker auto-updater) is **archived** on GitHub. Its last release was v1.7.1, 2023-11-11 | [containrrr/watchtower](https://github.com/containrrr/watchtower) (API `archived: true`) |
| RAUC writes images to inactive slots (classic A/B). The bootloader falls back if the new system fails to boot, with `mark-good` / `mark-bad` | [RAUC docs](https://rauc.readthedocs.io/en/latest/basic.html) |
| apt can install a specific older version (`package=version`) if that version is available | [`apt-get(8)`](https://manpages.debian.org/trixie/apt/apt-get.8.en.html) |

### Options

| Option | How it works | Offline behaviour | Failure / rollback safety | CI work needed | Rough effort |
|---|---|---|---|---|---|
| **Updater script on a timer** | A shell or Python script run by a systemd timer, a NetworkManager `up` / `connectivity-change` hook, or by hand. It reads the latest Release (or a fixed `latest/download` URL), compares the tag with the served `version.json`, downloads the zip and checks the SHA-256 digest. It unzips into a new versioned folder and swaps a `current` symlink with one `rename()`. Uses only tools already in the image | The download fails and the old build keeps being served. The timer retries, and `Persistent=` catches up missed runs | The served folder changes only at the atomic rename, so the Panel gets the whole old or the whole new build. A power cut mid-download leaves only a stray folder. **Rollback is local and offline** (point the symlink back) if previous folders are kept, or re-fetch an older Release when online. A build that unpacks fine but doesn't work is not caught without a health check (_open_). Needs correct time for TLS | The Release workflow from [Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85), with a **stable asset name**. The digest comes free | **S–M** |
| **Git pull of a build branch** | CI commits each build to a branch, and the Pi runs `git fetch` and checks out into a new folder before the same symlink swap (`git` is preinstalled) | As above | Checking out into the served folder in place would change files one by one (_inference_), so the symlink pattern is still needed. Rollback is an earlier commit. History grows on the SD card with every build (_inference_) | Push build output to a branch, which departs from the Release decided in [Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85) | **S–M** |
| **Debian package + own apt repo** | CI builds a `.deb` per tag and publishes an apt repo. The Pi upgrades on a timer or with `unattended-upgrades` (not preinstalled) | apt fails and nothing changes | Rollback with `package=version` if that version is still in the repo. Whether the served folder stays consistent during unpacking is _not verified_ | Packaging, repo hosting and a signing key | **M–L** |
| **Container + Podman auto-update** | CI builds an image (web server + build) and pushes it to a registry. The Pi runs it as a systemd unit, and `podman auto-update` runs daily | The registry is unreachable, so nothing changes | Rolls back automatically only if the **restart fails**. A container that starts but serves a broken Dashboard is not caught. Adds a container runtime that isn't in the image and ties into the server choice in [Serving the Dashboard to the Panel and Phones](https://github.com/jensdenbraber/ProjectLars/issues/88). Watchtower, the usual Docker equivalent, is archived | Image build and registry push | **M–L** |
| **Whole-system A/B (RAUC or similar)** | The whole OS image updates into an inactive slot, with bootloader fallback | Nothing changes | The strongest rollback (boot-level), but built for whole systems and fleets | Building OS images | **L** or more |
| **Manual, remote shell from a Phone** | Raspberry Pi Connect's browser shell, then the same steps by hand. Not automatic | Needs internet on the Pi, and a Raspberry Pi ID | As safe as the steps typed | None beyond the Release | **S** to enable, plus effort per update |

- **Getting a build onto a Pi that never has internet** means a courier: a Phone or a USB stick carrying the zip. Either needs something on the Pi to receive and install it, such as an upload endpoint or a service watching for USB sticks. That's a service besides the static file server [ADR 0001](https://github.com/jensdenbraber/ProjectLars/blob/b50bc1b/docs/adr/0001-static-spa-asks-nothing-of-its-server.md) describes. Not researched further.
- **The Fresh water sensor's "pull from the Pi" option and this updater could share one piece:** the Pi fetching Release assets when online.

### Keeping the Panel working during and after an update

- **A running Panel keeps showing the build it loaded.** It shows a new build only after a reload (_inference: browser behaviour, not tested on the Panel_). How the Panel would notice (for example, by polling `version.json`) is a design question for a later map.
- **The HTML must not be cached.** Without `Cache-Control: no-cache` on `index.html`, a reload can keep using the old HTML, which points at old asset files. Without any caching header, a browser may cache by heuristic ([Vite](https://vite.dev/guide/build#load-error-handling); [RFC 9111](https://www.rfc-editor.org/rfc/rfc9111#section-4.2.2)). Phones behave the same.
- **Keeping the previous build's folder** also keeps its assets reachable for pages loaded before the swap. That only matters if the build lazy-loads code (_inference from Vite's note_).
- **With the overlay file system on, every update is lost at the next reboot.** An updater would need a writable place outside the overlay, or the overlay switched off ([Raspberry Pi docs](https://www.raspberrypi.com/documentation/computers/configuration.html#overlay-filesystem)).

## Open gaps

- **Which board, and how much flash, the Fresh water sensor really has.** CI builds for a D1 R1, and the sketch says D1 mini. Both are 4 MB if genuine; a Lite or clone module may have 1 MB. Reading the flash chip over USB (for example with esptool's `flash_id`) would settle it. Also whether the flashed firmware is the committed one, which is already asked in the survey list of the earlier [Lars's MQTT data today](https://github.com/jensdenbraber/ProjectLars/blob/research/lars-mqtt-data-today/research/lars-mqtt-data-today.md) research.
- **Whether Lars has internet at all, and through what.** Campsite Wi-Fi, a Phone hotspot or a mobile router. Is the Pi a client or the access point of Lars's Wi-Fi? Does the sensor's Wi-Fi reach the internet?
- **Power cut during the post-reboot copy:** concluded from source only. The copy time was not measured.
- **Not measured:** ESPHome and Tasmota image sizes for this sensor, HTTPS with full certificate checking (certificate store size, whether GitHub's download host supports smaller TLS buffers), and Phone browsers uploading a `.bin`.
- **Pi-side unknowns:**
  - Which Pi OS release Lars's Pi runs (NetworkManager and Connect need Bookworm or later).
  - Whether the overlay file system is on.
  - Whether Pi OS sets a NetworkManager connectivity-check URI.
  - Which web server serves the Dashboard; symlink-following was checked only for nginx.
- **Nothing was run on the sensor or the Pi.** The compiles ran on a Windows dev machine.
