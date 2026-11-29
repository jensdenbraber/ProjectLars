# Reading a camper's batteries, solar and Shore power from a Pi

Research for [Reading a camper's batteries, solar and Shore power from a Pi](https://github.com/jensdenbraber/ProjectLars/issues/112), on the map [Gap inventory for Lars](https://github.com/jensdenbraber/ProjectLars/issues/109).

**Checked:** 2026-11-29. Versions, dates, star counts and prices are as of that day. Source links point at fixed tags or commits where the project has them.

**Method:** I read manufacturers' manuals, datasheets, protocol documents and price lists, the projects' own repositories (README and source at a tag or commit), release pages and package registries (PyPI). Repository numbers come from the GitHub API (`gh api repos/<owner>/<repo>`). **Nothing was connected to or run on hardware.** Anything I could not confirm is marked _unconfirmed_ and collected under [Open gaps](#open-gaps).

**Prices** are rough:

- **[PL]** means Victron's public price list "Pricelist 2026 Q4, EX VAT, C EURO" ([PDF](https://www.victronenergy.com/media/pricelist/Pricelist_Web_Victron__EUR_C_2026-Q4_003.pdf), linked from [victronenergy.com/information/pricelist](https://www.victronenergy.com/information/pricelist)). These are **excluding VAT**, and Victron calls them "a guideline only".
- Every other price is a named retailer's or the maker's own price on 2026-11-29, including VAT unless stated. A price marked _snippet_ comes from a search result whose page I could not open.

**Effort** figures are my own estimates, not taken from any source. [How the effort was estimated](#how-the-effort-was-estimated) states the assumptions.

## The question

What are the common ways a camper's power system reports its Readings, and how would each get onto Lars's MQTT broker from the Pi or an ESP? The Readings in question:

- the Leisure battery's state of charge, voltage and current;
- the Starter battery's voltage;
- charging;
- solar yield;
- whether Shore power is connected, and how much is drawn.

For each hardware family the ticket asks for:

- the parts to buy, with rough cost;
- the fitting it takes;
- existing open-source software that publishes it to MQTT, and how alive it is;
- a rough effort to get the Readings onto the broker.

Which family applies to Lars is for [Survey Lars's power system, Gray water tank and gas bottles](https://github.com/jensdenbraber/ProjectLars/issues/111) to find out. This note maps the options and doesn't pick one. It doesn't design topics or firmware either.

What Lars has today, for context:

- a Raspberry Pi 4 running Mosquitto and Zigbee2MQTT;
- an ESP8266 on Wi-Fi publishing the Fresh water level. Its firmware is a hand-written Arduino sketch ([`WaterTankLevels.ino`](https://github.com/jensdenbraber/ProjectLars.Devices/tree/main/EmbeddedDevices/WaterTankLevels)), not ESPHome.

## Answer in brief

- **Victron kit is the best served.** There are three independent routes, each with maintained open-source software:
  - a VE.Direct cable to the Pi's USB or to an ESP32;
  - Bluetooth Instant Readout, received by the Pi's own Bluetooth or by an ESP32;
  - a GX device (or Venus OS on a separate Pi), which runs its own MQTT broker.

  With the hardware in place, each route is about half a day to two days.
- **Shore power connected, and its usage, is the hard Reading.**
  - Directly, only a Victron MultiPlus/Quattro (over VE.Bus) and some factory power centres report it.
  - Battery monitors, solar controllers and BMSes never do.
  - Otherwise it takes a 230 V meter. Options are a Shelly with built-in MQTT, a Zigbee DIN-rail meter through the Zigbee2MQTT Lars already runs, or a PZEM-004T on an ESP. Each needs fitting in the 230 V installation, which the makers say is a job for a qualified electrician.
- **Votronic** has one maintained project, [syssi/esphome-votronic](https://github.com/syssi/esphome-votronic/tree/4.1.0) (release 4.1.0, 2026-11-21).
  - It reads either the S-BC Bluetooth Connector (€152 list price) or the wired "display link".
  - Through the S-BC there is no data from the mains charger.
- **Factory power centres have no maintained open-source reader that puts their power data on MQTT.** This covers Schaudt/Lippert EBL, CI-BUS, CBE, Nordelettronica and Büttner. Reading them means your own hardware and firmware on a panel cable or a bus, which is days to weeks of work.
- **A lithium BMS over Bluetooth** is well served by syssi's ESPHome components and by `batmon-ha`, which runs standalone on a Pi. But it covers only the Leisure battery.
- **A DIY shunt on an ESP32** has cheap parts (about €40–85) and ESPHome components for every chip involved. ESPHome has no state-of-charge component, so SoC needs your own logic. The shunt has to go in the Leisure battery's main negative.
- **Across families:**
  - Most ESP routes are ESPHome external components. ESPHome publishes plain MQTT once its `api:` section is removed. It would be a new toolchain for Lars, because today's ESP firmware is an Arduino sketch.
  - Two Pi-side Bluetooth programs need Python ≥ 3.12. Raspberry Pi OS Bookworm has 3.11; Trixie has 3.13.

## Which family reports which Reading

✓ = reported directly. (✓) = only with a specific product, setting or wiring, or only inferred (see the family's section). – = not reported.

| Family | Leisure SoC | Leisure V | Leisure I | Starter V | Charging | Solar yield | Shore power connected | Shore power usage |
|---|---|---|---|---|---|---|---|---|
| [Victron VE.Direct](#victron-vedirect-wired) | ✓ (shunt/BMV) | ✓ | ✓ | (✓) aux input wired as starter | ✓ (charger state, battery I) | ✓ (MPPT) | (✓) inferred from a charger running | – |
| [Victron Bluetooth Instant Readout](#victron-bluetooth-instant-readout) | ✓ | ✓ | ✓ | (✓) aux input wired as starter | ✓ | ✓ | (✓) MultiPlus/Quattro + VE.Bus Smart dongle | (✓) same; Blue Smart charger gives AC current |
| [Victron GX / Venus OS](#victron-gx-device-or-venus-os-on-a-pi) | ✓ | ✓ | ✓ | (✓) | ✓ | ✓ | (✓) with a MultiPlus/Quattro | (✓) with a MultiPlus/Quattro |
| [Victron VE.Bus via MK3-USB](#victron-vebus-multiplus-and-quattro-without-a-gx) | ✓ (Multi's own) | ✓ | ✓ | – | ✓ | – | ✓ | ✓ |
| [Votronic](#votronic) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | (✓) inferred, or a VZE Sirius input with no open reader | – |
| [Factory power centres](#factory-power-centres-schaudt-ebl-ci-bus-cbe-nordelettronica-büttner) | (✓) Hymer Connect only | (✓) | (✓) | (✓) | (✓) | (✓) | (✓) | – |
| [Lithium BMS](#lithium-bms-over-bluetooth) | ✓ | ✓ | ✓ | – | (✓) sign of I | – | – | – |
| [Budget controllers and shunts](#budget-solar-controllers-and-shunts) | ✓ (shunt) | ✓ | ✓ | (✓) Renogy Smart Shunt, BM2/BM6 clip-on | ✓ | ✓ (controller) | – | – |
| [DIY DC sensing on an ESP32](#diy-dc-sensing-on-an-esp32) | (✓) own logic | ✓ | ✓ | ✓ | (✓) sign of I | (✓) second shunt | – | – |
| [Shore power meters](#shore-power-meters) | – | – | – | – | – | – | ✓ | ✓ |

The families combine. For example, a battery monitor plus a solar controller plus a Shore power meter covers every Reading.

## Comparison

### Fitted kit that already reports

| Family | Parts and rough cost | Fitting | Readings | Open-source to MQTT, and how alive | Rough effort |
|---|---|---|---|---|---|
| **Victron VE.Direct, to the Pi** | VE.Direct to USB interface €30 [PL] per device | Plug into the device's VE.Direct port, USB into the Pi | Shunt: SoC, V, I, Starter V (aux). MPPT: PV power, yield. Charger state | Pi-side daemons are small or dormant: karioja/vedirect (last commit 2020), metrafonic/asyncio-vedirect-mqtt (v1.2.4, 2025-11). The protocol is plain text | ½–1 day first device, +1–2 h each extra |
| **Victron VE.Direct, to an ESP32** | ESP32 €7–9, JST-PH cable €3, isolator or level shifter for 5 V ports (_price unconfirmed_) | Own 5 V supply for the ESP. Victron advises its isolated cables | Same | KinDR007/VictronMPPT-ESPHOME: 419 stars, 2.0.0 on 2026-11-21, one UART per device. OpenDTU-OnBattery (523 stars) | 1–2 days |
| **Victron Bluetooth Instant Readout** | €0 for Smart products (the Pi's own BLE) or an ESP32 €4.50–9. VE.Direct BT dongle €42 [PL]; VE.Bus Smart dongle €100 [PL] | None. Enable per device in VictronConnect and copy its key | Shunt: SoC, V, I, Starter V (aux). MPPT: PV power, yield. Charger state. Shore connected and power only with a MultiPlus/Quattro and VE.Bus Smart dongle | Pi: keshavdv/victron-ble (v0.9.3), victron-ble2mqtt (v0.8.3, 2026-11-28, Python ≥ 3.12), Theengs Gateway (v1.8.0). ESP: esphome-victron_ble (419 stars; breaks on ESPHome 2026.11.0, open issue), OpenMQTTGateway (v1.9.1) | ½–1 day (Pi), 1 day (ESP) |
| **Victron GX (Cerbo GX)** | Cerbo GX €265 / €324 (MK2 / MK3) [PL], VE.Direct cables €15 [PL] | 12 V supply; cable to each device; join Lars's network | Everything the connected Victron devices know, incl. Shore power from a MultiPlus | Victron's own dbus-flashmq (Venus OS v3.85, 2026-10-22). Not retained; a keepalive must be sent | 1–2 days |
| **Victron Venus OS on a second Pi** | A second Pi and SD card (_price not checked_), VE.Direct-USB €30 per device [PL], MK3-USB €73 [PL] | As for the GX. It's a whole OS image, so it can't share Lars's Pi | Same as GX | Same as GX. Images are official, but support is "community effort" | 1–2 days |
| **Victron VE.Bus via MK3-USB** | MK3-USB €73 [PL] | RJ45 patch cable to the Multi's VE.Bus port. Blocks a GX while connected | Shore connected (Mains LED), AC in V/I, battery V/I/SoC | diebietse/invertergui: Go, MQTT built in, v2.3.0 on 2026-02-17 | ½–1 day |
| **Votronic, Bluetooth** | S-BC Bluetooth Connector €151.90 list (€129.29 Offgridtec), ESP32 €9 | Plug the S-BC between controller/shunt and its display | Leisure V/I/SoC, Starter V, PV V/I/P, charge state. No mains charger data | syssi/esphome-votronic: 30 stars, 4.1.0 on 2026-11-21 | 1 day |
| **Votronic, display link** | ESP32 €9, RJ12 cable | RJ12 socket on regulator, Triple, VCC or shunt | Battery, PV, charger and charging-converter groups | Same project. Whether a level shifter is needed is an open issue | 1–2 days |
| **Factory power centres** (Schaudt EBL, CI-BUS, CBE, Nordelettronica, Büttner) | ESP32 €9 plus ADC or RS485 module €5.50–8 | Tap the panel cable or listen on the bus, alongside the factory panel | EBL: battery voltages and 230 V present as panel signals. Nordelettronica: V and mains flag. CI-BUS: varies | No maintained project publishes their power data to MQTT. A few one-person, 0–9 star projects | 3–10 days, with risk |
| **Lithium BMS over Bluetooth** | €0 (the Pi's own BLE) or ESP32 €4.50–9 | None. The phone app and the reader compete for the one connection | Leisure SoC, V, I, cells, temperatures. Nothing else | syssi/esphome-jk-bms (1,059 stars, 3.1.0 on 2026-11-20), esphome-jbd-bms (2.6.0), esphome-daly-bms (1.5.0). batmon-ha (537 stars) runs standalone | ½–1½ days |
| **Budget controllers and shunts** (Renogy, EPEver, Junctek, BM2/BM6) | Renogy BT-1/BT-2 €39.99; USB-RS485 €3–9; BM6 €26–28 (_snippet_) | Plug-in module, or an RS485 cable | Controller: solar, battery. Renogy Smart Shunt: SoC, V, I, Starter V. BM2/BM6: Starter V | renogy-bt (v4.2, MQTT built in). EPEver via ESPHome or EPEver2MQTT (V2.6.0). Junctek readers stale (2023–2025) | ½–2 days |

### Adding sensing where nothing reports

| Family | Parts and rough cost | Fitting | Readings | Open-source to MQTT, and how alive | Rough effort |
|---|---|---|---|---|---|
| **DIY DC sensing on an ESP32** | ESP32 €9, INA226 €6.50, ADS1115 €5.50, buck converter €3, 100 A / 75 mV shunt €16–60. Total about €40–85 | Shunt in the Leisure battery's main negative, so all current passes it. Fused sense wires to both batteries | Leisure V, I. SoC by own coulomb counting. Starter V. Solar with a second shunt | ESPHome 2026.11.1 (2026-11-25), components `ina226`, `ina2xx`, `ads1115`, `integration`. No SoC component | 2–5 days |
| **Shelly energy meter** | EM Gen3 €44–59, Pro EM-50 €71–102 | 230 V, by an electrician; needs Lars's Wi-Fi | Shore connected (voltage, or its last will) and usage | Native local MQTT in the firmware, no custom software | 1–2 h after fitting |
| **Zigbee DIN-rail meter** | About €35 (_snippet_) | 230 V, by an electrician | Shore connected and usage | Zigbee2MQTT, already on Lars (2.14.3, 2026-11-01) | 1 h after fitting |
| **PZEM-004T or Eastron SDM120 on an ESP** | PZEM €9–27 or SDM120 €48, plus RS485 €8, ESP32 €9 | 230 V, by an electrician | Shore V, A, W, kWh | ESPHome `pzemac`, `sdm_meter` | 1 day after fitting |

## Victron VE.Direct (wired)

### Protocol

- Victron publishes the protocol: "VE.Direct Protocol" v3.34, 14 April 2025 ([PDF](https://www.victronenergy.com/upload/documents/VE.Direct-Protocol-3.34.pdf)).
  - **Text-mode** sends every run-time field by itself. **HEX-mode** can read and write ([same PDF](https://www.victronenergy.com/upload/documents/VE.Direct-Protocol-3.34.pdf), [FAQ](https://www.victronenergy.com/live/vedirect_protocol:faq)).
  - "The device transmits blocks of data at 1 second intervals." Each line is `<label><TAB><value>`, and a checksum ends each block ([PDF](https://www.victronenergy.com/upload/documents/VE.Direct-Protocol-3.34.pdf)).
- **Serial and connector:**
  - 19200 baud, 8N1.
  - 4-pin JST PH 2.0 mm: 1 GND, 2 RX, 3 TX, 4 Power+ ([PDF](https://www.victronenergy.com/upload/documents/VE.Direct-Protocol-3.34.pdf)).
  - The power pin gives at most 10 mA average, so it can't power an ESP ([FAQ Q5](https://www.victronenergy.com/live/vedirect_protocol:faq)).
  - Signal level "depends on the product": 5 V on MPPTs, 3.3 V on the BMV-700 and some inverters. Victron's own USB interface adapts to either ([FAQ Q4](https://www.victronenergy.com/live/_export/raw/vedirect_protocol:faq)).
- **Text-mode fields for our Readings** ([PDF](https://www.victronenergy.com/upload/documents/VE.Direct-Protocol-3.34.pdf)):

  | Field | Meaning |
  |---|---|
  | `V` | Battery voltage, mV |
  | `I` | Battery current, mA. Positive is charging |
  | `P` | Power, W |
  | `CE` | Consumed Ah, mAh |
  | `SOC` | State of charge, per mille |
  | `VS` | Auxiliary (starter) voltage, mV. Sent only when the aux input is set to Starter battery |
  | `PPV` | Panel power, W (MPPT) |
  | `H20` / `H22` | Yield today / yesterday, 0.01 kWh |
  | `H19` | Total yield, 0.01 kWh |
  | `CS` | Charge state: bulk, absorption, float, … |

- **There are no AC-input fields in Text-mode.** Only Phoenix inverters send AC *output* (`AC_OUT_*`). So VE.Direct cannot tell whether Shore power is connected ([PDF](https://www.victronenergy.com/upload/documents/VE.Direct-Protocol-3.34.pdf)).

### Products with a VE.Direct port

- **SmartShunt** and **BMV-712 Smart**: yes. Their aux input measures a starter battery, the midpoint, or temperature ([SmartShunt datasheet](https://www.victronenergy.com/upload/documents/Datasheet-SmartShunt-EN.pdf), [BMV-712 datasheet](https://www.victronenergy.com/upload/documents/Datasheet-BMV-712-Smart-EN.pdf)).
- **SmartSolar / BlueSolar MPPT**: yes ([protocol PID list](https://www.victronenergy.com/upload/documents/VE.Direct-Protocol-3.34.pdf)).
- **Orion XS 12/12-50A** DC-DC charger: yes ([datasheet](https://www.victronenergy.com/upload/documents/Datasheet-Orion-XS-DC-DC-battery-charger-EN.pdf)). The **Orion-Tr Smart** has none: "not equipped with a VE.Direct port" ([datasheet](https://www.victronenergy.com/upload/documents/Datasheet-Orion-Tr-Smart-DC-DC-chargers-isolated-250-400W-EN.pdf)).
- **Smart IP43** mains charger: yes ([datasheet](https://www.victronenergy.com/upload/documents/Datasheet-Smart-IP43-Charger-120-240V-EN-.pdf)). Over VE.Direct it reports only its charge state and output, so Shore power could only be inferred from it running.
- **Blue Smart IP22** charger: no VE.Direct, Bluetooth only ([datasheet](https://www.victronenergy.com/upload/documents/Datasheet-Blue-Smart-IP22-Charger-230-VAC-EN.pdf)).

### Parts

| Part | Number | Price |
|---|---|---|
| VE.Direct to USB interface | ASS030530010 | €30 [PL] |
| VE.Direct to USB-C interface | ASS030530030 | €30 [PL] |
| VE.Direct cable, 0.3 m / 1.8 m | ASS030530203 / ASS030530218 | €15 [PL] |

- The USB interface gives "a virtual comport through USB as well as galvanic isolation" ([protocol PDF](https://www.victronenergy.com/upload/documents/VE.Direct-Protocol-3.34.pdf)).
- **DIY parts for an ESP32:**
  - ESP32 board: €6.80 at BerryBase (shown as not available) ([BerryBase](https://www.berrybase.de/en/esp32-nodemcu-development-board)) or €9.00 at TinyTronics ([TinyTronics](https://www.tinytronics.nl/en/development-boards/microcontroller-boards/with-wi-fi/esp32-wifi-and-bluetooth-board-cp2102)).
  - JST-PH 4-pin cable: €3.22 at DigiKey ([DigiKey](https://www.digikey.de/en/products/detail/pololu/5621/26887399)).
  - For 5 V ports, an ADUM1201 isolator, a level shifter or a divider ([KinDR007 README](https://github.com/KinDR007/VictronMPPT-ESPHOME/tree/2.0.0), [OpenDTU-OnBattery docs](https://opendtu-onbattery.net/hardware/vedirect/)).
- Victron on DIY cables: "We strongly recommend to not make cables yourself… the original ones have isolation: really necessary" ([Venus OS on Raspberry Pi wiki](https://github.com/victronenergy/venus/wiki/raspberrypi-install-venus-image)).

### Software

**ESP side**

- **[KinDR007/VictronMPPT-ESPHOME](https://github.com/KinDR007/VictronMPPT-ESPHOME/tree/2.0.0)** (ESPHome external component).
  - MIT, 419 stars, release 2.0.0 on 2026-11-21.
  - For "all Victron devices providing a ve.direct port". It maps V, VS, I, P, SOC, CE, PPV, H19–H23, CS and others.
  - Multiple devices work, one UART each.
  - Its examples have an `mqtt:` block.
- **[hoylabs/OpenDTU-OnBattery](https://github.com/hoylabs/OpenDTU-OnBattery)** (ESP32 firmware).
  - GPL-2.0, 523 stars, release 2026.07.23, last commit 2026-11-27.
  - Reads up to 3 Victron charge controllers per ESP32, and a SmartShunt as battery ([docs](https://opendtu-onbattery.net/hardware/victron_charge_controllers/)).
  - Publishes MQTT itself, e.g. `victron/[serial]/PPV` ([topics](https://opendtu-onbattery.net/firmware/mqtt_topics/)).
  - Its main job is controlling Hoymiles inverters. Whether it runs without one is _unconfirmed_.
- **[krahabb/esphome-victron-vedirect](https://github.com/krahabb/esphome-victron-vedirect)**.
  - MIT, 12 stars, v2025.11.1, last commit 2026-11-05.
  - Speaks HEX and Text mode, so it can also write settings.
- **[RalfJL/VE.Direct2MQTT](https://github.com/RalfJL/VE.Direct2MQTT)** (Arduino, MIT, 68 stars). Last commit 2024-02-17, so stale.

**Pi side**

- **[karioja/vedirect](https://github.com/karioja/vedirect)**.
  - MIT, 102 stars. Last commit 2020-10-05, so dormant.
  - Its `examples/vedirect_mqtt.py` publishes each label to plain MQTT.
- **[metrafonic/asyncio-vedirect-mqtt](https://github.com/metrafonic/asyncio-vedirect-mqtt)**.
  - MIT, 11 stars, v1.2.4 on 2025-11-20.
  - Publishes in Home Assistant discovery format. It is "set up for use with SmartSolar devices", one port per process.
- **[dirkjanfaber/node-red-contrib-victron-vedirect-usb](https://github.com/dirkjanfaber/node-red-contrib-victron-vedirect-usb)** (Node-RED node).
  - v1.0.3 on 2026-09-02. The author's profile lists Victron as employer.
  - MQTT would go through Node-RED's own MQTT node.

### Fitting

- Plug into the VE.Direct port. The MPPT manual lists connecting VE.Direct as the last install step and asks for no power-down. On small MPPTs (75/10 to 100/20), a load-configuration jumper in the socket must come out first ([MPPT manual](https://www.victronenergy.com/upload/documents/Manual_SmartSolar_MPPT_75-10_up_to_100-20/29694-MPPT_solar_charger_manual-pdf.pdf)).
- **Starter battery voltage on a SmartShunt / BMV:**
  - A fused cable runs from the Aux terminal to the Starter battery's plus.
  - The Starter battery's minus must be on the system side of the shunt.
  - Then set Aux input = Starter battery in VictronConnect ([BMV and SmartShunt manual](https://www.victronenergy.com/upload/documents/SmartShunt/9172-Manual_BMV_and_SmartShunt-pdf-en.pdf)).

## Victron Bluetooth Instant Readout

### What it is

- VictronConnect shows key data from Smart products "without connecting to them". It is "Encrypted data", **off by default**, and switched on per device under Product info ([VictronConnect manual](https://www.victronenergy.com/media/pg/VictronConnect_app/en/stored-trends---instant-readout.html)).
- **The protocol:**
  - Victron published it as "Extra manufacturer data" (wiki page dated 2022-12-14) ([PDF](https://communityarchive.victronenergy.com/storage/attachments/extra-manufacturer-data-2022-12-14.pdf), shared in [this community thread](https://communityarchive.victronenergy.com/questions/187303/victron-bluetooth-advertising-protocol.html)).
  - Data rides in BLE advertisements and is encrypted with AES-CTR using a per-device key.
  - The key changes when the Bluetooth PIN is changed ([PDF](https://communityarchive.victronenergy.com/storage/attachments/extra-manufacturer-data-2022-12-14.pdf)).
- **The key:** a Victron staff member wrote that "per VictronConnect v5.93… you can see the keys" ([thread](https://communityarchive.victronenergy.com/questions/187303/victron-bluetooth-advertising-protocol.html)).
- **Rate:** Victron staff say frames "are sent permanently (unless bluetooth is turned off on the product)". No rate is specified ([thread](https://communityarchive.victronenergy.com/questions/187303/victron-bluetooth-advertising-protocol.html)).
- **While the app is connected:** an open VictronConnect connection stops the advertisements. Victron doesn't say so; two third parties do ([esphome-victron_ble README](https://github.com/Fabian-Schmidt/esphome-victron_ble/tree/3e317e637735e36115bdb415e373200929f89bb3), [Home Assistant docs](https://www.home-assistant.io/integrations/victron_ble/)).

### Records that carry our Readings

All from the [protocol PDF](https://communityarchive.victronenergy.com/storage/attachments/extra-manufacturer-data-2022-12-14.pdf).

| Record | Fields that matter |
|---|---|
| Battery Monitor (0x02) | Battery V, battery I, SOC, consumed Ah. An aux field that is the starter voltage when the aux input mode is 0 |
| Solar Charger (0x01) | Device state, battery V/I, yield today, PV power |
| DC/DC converter (0x04, Orion Smart) | State, input and output V. No current |
| Orion XS (0x0F) | Input and output V and I. Not in the PDF; layout posted by Victron staff ([forum](https://community.victronenergy.com/t/orion-xs-12v-12v-50a-bluetooth-advertising-data/2183)) |
| AC Charger (0x08, Blue Smart) | State, output V/I, and the AC input current. The PDF says this layout "is still to be determined and might change" |
| VE.Bus (0x0C, MultiPlus/Quattro) | Battery V/I, SOC, **Active AC in** (0 = AC in 1, 1 = AC in 2, 2 = not connected), **Active AC in power** (W), AC out power |

### Products

- **Victron's compatibility table lists:** SmartSolar, SmartShunt, BMV-712, Smart Battery Sense, Orion-Tr Smart, Orion XS, Lynx Smart BMS, Smart BatteryProtect and the VE.Bus Smart dongle, among others. It adds: "Products not listed are not supported even though they have Bluetooth" ([VictronConnect manual §11.3](https://www.victronenergy.com/media/pg/VictronConnect_app/en/stored-trends---instant-readout.html)).
- **Non-Bluetooth VE.Direct products** (BlueSolar MPPT, BMV-700/702, Phoenix VE.Direct) get Instant Readout through the **VE.Direct Bluetooth Smart dongle**, firmware ≥ 2.41 ([dongle manual](https://www.victronenergy.com/media/pg/VE.Direct_Bluetooth_Smart_dongle_manual/en/introduction.html)). Price €42 [PL].
- **MultiPlus / Quattro** need the **VE.Bus Smart dongle** for "Instant Readout to display the most important data of the inverter/charger" ([dongle manual](https://www.victronenergy.com/media/pg/VE.Bus_Smart_Dongle/en/introduction.html)). Price €100 [PL].
  - When a GX is present the dongle goes to background mode, and "AC voltage, current, and power readings are missing" ([dongle manual PDF](https://www.victronenergy.com/upload/documents/VE.Bus_Smart_Dongle/106441-VE_Bus_Smart_Dongle-pdf-en.pdf)).
- **Blue Smart IP22 / IP67 chargers:** Instant Readout "requires firmware v3.61 or above" ([IP22 manual](https://www.victronenergy.com/media/pg/Blue_Smart_IP22_Charger_230V_manual/en/monitoring---bsc---psc.html), [IP67 manual](https://www.victronenergy.com/media/pg/Blue_Smart_IP67_Charger_230V_manual/en/monitoring---bsc---psc.html)). Chargers made before a 2019 hardware change can't get it, per a community post ([forum](https://community.victronenergy.com/t/blue-smart-charger-firmware/7233); the poster is not confirmed as Victron staff).

### Software

**Pi side**

- **[keshavdv/victron-ble](https://github.com/keshavdv/victron-ble/tree/v0.9.3)** (Python library and CLI, no MQTT).
  - Unlicense, 182 stars, v0.9.3 on 2025-11-13, last commit 2026-01-16.
  - Parses every record above, including VE.Bus `ac_in_state` / `ac_in_power` and the battery monitor's `starter_voltage`. It does not parse Inverter RS.
  - Built on bleak and BlueZ ([PyPI](https://pypi.org/project/victron-ble/0.9.3/)).
- **[jedie/victron-ble2mqtt](https://codeberg.org/jedie/victron-ble2mqtt/src/tag/v0.8.3)** (MQTT daemon on top of victron-ble).
  - GPL-3.0-or-later, v0.8.3 on PyPI 2026-11-28. It moved from GitHub to Codeberg.
  - Publishes Home Assistant-style discovery messages to any broker, and can install itself as a systemd service. It has dedicated handlers for battery monitor and solar charger, and a generic fallback for the rest.
  - **Requires Python ≥ 3.12** ([PyPI](https://pypi.org/project/victron-ble2mqtt/0.8.3/)).
- **[Theengs Gateway](https://github.com/theengs/gateway/blob/v1.8.0/docs/use/use.md)** (general BLE-to-MQTT gateway).
  - GPL-3.0, 177 stars, v1.8.0 on 2026-10-13. Keys are passed with `--bindkeys`.
  - Its decoder (v2.5.2) handles BMV-712, SmartShunt (with aux voltage), Blue Smart charger, SmartSolar, Orion and Battery Sense. It has **no VE.Bus decoder** ([decoder docs](https://github.com/theengs/decoder/tree/v2.5.2/docs/devices)).

**ESP side**

- **[Fabian-Schmidt/esphome-victron_ble](https://github.com/Fabian-Schmidt/esphome-victron_ble/tree/3e317e637735e36115bdb415e373200929f89bb3)** (ESPHome external component).
  - GPL-3.0, 419 stars, no releases. Last commit on main 2025-06-29.
  - Supports every record type, including `ACTIVE_AC_IN` and `ACTIVE_AC_IN_POWER`.
  - **It doesn't build on ESPHome 2026.11.0.** [Issue #147](https://github.com/Fabian-Schmidt/esphome-victron_ble/issues/147), opened 2026-11-19, is still open.
  - A fork, [havanti/esphome-victron](https://github.com/havanti/esphome-victron/blob/main/README.en.md) (5 stars, last commit 2026-11-25), builds on 2026.11.1.
- **[1technophile/OpenMQTTGateway](https://github.com/1technophile/OpenMQTTGateway/blob/v1.9.1/main/User_config.h)** (ESP32 BLE-to-MQTT firmware).
  - GPL-3.0, 4,131 stars, v1.9.1 on 2026-11-10.
  - Decrypts Victron advertisements with keys set in its web UI ([docs](https://github.com/1technophile/OpenMQTTGateway/blob/v1.9.1/docs/use/webui.md)). It uses the same decoder as Theengs, so no VE.Bus.
- **[mp-se/victron-receiver](https://github.com/mp-se/victron-receiver/releases/tag/0.8.4)** (ESP32 firmware with a web UI and MQTT).
  - 11 stars, 0.8.4 on 2026-04-22. It doesn't support VE.Bus yet.

### Fitting

- Nothing to wire for products that already have Bluetooth.
- Per device:
  1. connect once with VictronConnect;
  2. enable Instant Readout;
  3. copy the MAC address and key ([VictronConnect manual](https://www.victronenergy.com/media/pg/VictronConnect_app/en/stored-trends---instant-readout.html)).

## Victron GX device, or Venus OS on a Pi

### Prices

- Cerbo GX MK2 €265, Cerbo GX MK3 €324, Nucleo GX €219 (two VE.Direct ports and no VE.Bus port), Ekrano GX €602 [PL].
- The Cerbo GX has 3 VE.Direct ports, 2 VE.Bus ports and 3 USB ports, and runs on 8–70 VDC ([datasheet](https://www.victronenergy.com/upload/documents/Datasheet-Cerbo-GX-GX-Touch-EN-.pdf)).
- Cerbo-S GX is not in the 2026-Q4 list (_unconfirmed_ whether discontinued).

### Venus OS on a Raspberry Pi

- Victron publishes official images, but it "is a community effort… not supported like our commercial products" ([wiki](https://github.com/victronenergy/venus/wiki/raspberrypi-install-venus-image)).
- The Pi 4 is supported. The latest images are **v3.85, 2026-10-22** ([image feed](https://updates.victronenergy.com/feeds/venus/release/images/raspberrypi4/)).
- **It is a whole OS image** (`.wic.gz`), not a package: "There is no apt-get." It therefore can't run on Lars's existing Pi next to Mosquitto, Zigbee2MQTT and the Panel; it needs its own Pi ([wiki](https://github.com/victronenergy/venus/wiki/raspberrypi-install-venus-image)).
- VE.Bus on a Pi needs an MK3-USB ([wiki](https://github.com/victronenergy/venus/wiki/raspberrypi-install-venus-image)).

### Its MQTT

From the [dbus-flashmq README](https://github.com/victronenergy/dbus-flashmq) unless stated.

- **Topics:** `N/<portal ID>/<service_type>/<device instance>/<D-Bus path>`, with a JSON payload `{"value": …}`.
- **Not retained.** A client must publish to `R/<portal ID>/keepalive` to get every value, then keep sending keepalives, or the GX stops publishing.
- **Switching it on:** off by default, under Settings → Integrations → MQTT Access ([Cerbo GX manual](https://www.victronenergy.com/media/pg/Cerbo_GX/en/configuration.html)). Plain port 1883 is open only under the "Weak" or "Unsecured" security profile; the default profile uses TLS on 8883 ([manual](https://www.victronenergy.com/media/pg/Cerbo-S_GX/en/troubleshooting.html)).
- **Bridging:** the README documents bridging only to Victron's VRM servers. I found no supported way to bridge the GX *to* Lars's broker. The other direction works: Lars's Mosquitto can bridge *from* the GX ([mosquitto.conf](https://mosquitto.org/man/mosquitto-conf-5.html)), though something still has to send the keepalive.
- **Paths for our Readings** ([Venus D-Bus wiki](https://github.com/victronenergy/venus/wiki/dbus), which promises no stability):

  | Reading | Service | Paths |
  |---|---|---|
  | Leisure battery | `battery` | `/Soc`, `/Dc/0/Voltage`, `/Dc/0/Current` |
  | Starter battery | `battery` | `/Dc/1/Voltage` |
  | Solar | `solarcharger` | `/Yield/Power`, `/Yield/User` |
  | Shore power | `vebus` | `/Ac/ActiveIn/ActiveInput` (240 = none), `/Ac/ActiveIn/P` |
  | Shore power source | `system` | `/Ac/ActiveIn/Source` (3 = shore) |

- **Venus OS Large** adds Node-RED and Signal K, without Victron support ([Victron](https://www.victronenergy.com/live/venus-os:large)).

## Victron VE.Bus (MultiPlus and Quattro) without a GX

- **Victron's rules:**
  - "Direct third-party connections are not allowed"; interfacing goes through the MK2/MK3 among others.
  - The MK2 protocol is "a complicated protocol… we cannot give any support" ([Data communication white paper](https://www.victronenergy.com/upload/documents/Technical-Information-Data-communication-with-Victron-Energy-products_EN.pdf)).
- **The protocol:** published ([MK2 protocol 3.14](https://www.victronenergy.com/upload/documents/Technical-Information-Interfacing-with-VE-Bus-products-MK2-Protocol-3-14.pdf)). Its LED status includes a "Mains" bit, and it can read mains voltage and current.
- **Interface:** MK3-USB, €73 [PL]. While it is connected, "communication with a GX device will be blocked" ([VictronConnect manual](https://www.victronenergy.com/media/pg/VictronConnect_app/en/stored-trends---instant-readout.html)).
- **[diebietse/invertergui](https://github.com/diebietse/invertergui)** (Go, Docker image available):
  - BSD-3-Clause, 49 stars, v2.3.0 on 2026-02-17.
  - Reads through MK2/MK3 and publishes MQTT itself (`--mqtt.enabled`).
  - Gives the Mains LED, input V/I/F, output values, and battery V/I/SoC.
- **Others** have no MQTT of their own:
  - [j9brown/victron-mk3](https://github.com/j9brown/victron-mk3): a Python library plus a Home Assistant integration;
  - [yvesf/ve-ctrl-tool](https://github.com/yvesf/ve-ctrl-tool).
- **Fitting:** a factory-made straight RJ45 patch cable from the Multi's VE.Bus port to the MK3, with the unit powered on ([VE.Bus configuration guide](https://www.victronenergy.com/upload/documents/VictronConnect_configuration_guide_for_VE.Bus_products/15296-VE_Bus_Configuration_guide-pdf-en.pdf)).

## Votronic

### Products

- **Bluetooth Connector S-BC (1430):**
  - It plugs in "between the solar charge controller and the LCD Solar Computer S, or between the Smart-Shunt and the LCD Battery Computer S / VPC Jupiter". Existing displays keep working.
  - It works with:
    - SR/MPP solar controllers from serial number 14V00;
    - the Battery Computer S with Smart-Shunt from 17V06;
    - the VPC Jupiter;
    - the VBCS Triple CI.
  - It does not work with shunts from before 2017.
  - With a Triple it shows only the solar part: "Data of the internal mains charger and charge converter are not considered."
  - It accepts 4 simultaneous connections, so the phone app can stay connected.
  - Source: [manual](https://www.votronic.de/download/533/05-mess-und-anzeigegeraete/23920/1430-bluetooth-connector-s-bc-01-2026_d.pdf?lang=de).
  - Price: €151.90 list incl. VAT ([Votronic price list 2026](https://www.votronic.de/download/115/preisliste/21619/preisliste-2026-uvp.pdf?lang=de)), €129.29 at [Offgridtec](https://www.offgridtec.com/en/votronic-1430-bluetooth-connector-s-bc-incl.-energy-monitor-app.html).
- **LCD Battery Computer S + Smart-Shunt:** shows Leisure battery V, I, Ah/% and "the voltage of the starter battery" ([Votronic](https://www.votronic.de/lcd-batterie-computer-s-2/)).
- **Newer displays with CI-Bus and their own Bluetooth** (LCD Energy Monitor CI, VZE Sirius CI):
  - They exist; the Sirius has an "input for shore-power detection" ([Energy Monitor CI](https://www.votronic.de/lcd-energy-monitor-ci/), [VZE Sirius CI](https://www.votronic.de/mess-anzeigegeraete/vze-sirius-ci/)).
  - I found no open-source reader for their Bluetooth.

### Software

- **[syssi/esphome-votronic](https://github.com/syssi/esphome-votronic/tree/4.1.0)**: Apache-2.0, 30 stars, release 4.1.0 on 2026-11-21, 2 open issues. Needs ESPHome ≥ 2026.1.0.
- **Bluetooth route** (`votronic_ble`, ESP32), through the S-BC ([docs](https://github.com/syssi/esphome-votronic/blob/4.1.0/votronic_bluetooth.md)):
  - Supported: solar SR/MPP and Battery Computer S + Smart Shunt. VBCS Triple and VPC Jupiter are untested.
  - Fields: battery V, secondary (starter) battery V, current, SoC, PV V/I/P, charged Ah/Wh, status.
- **Wired "display link" route** (`votronic`, ESP32 or ESP8266, 1000 baud) ([docs](https://github.com/syssi/esphome-votronic/blob/4.1.0/votronic_display_link.md)):
  - Supported: solar SR, MPP/CI 1710–1726, VBCS Triple, VAC Triple, VCC 1212-30 and Smart Shunt.
  - Fields come in battery-computer, PV, charger and charging-converter groups ([sensor list](https://github.com/syssi/esphome-votronic/blob/4.1.0/components/votronic/sensor.py)). There is no "Shore power connected" field.
  - Newer part numbers in Votronic's 2026 list are not in its list.
- **Hardware for the wired route:**
  - A cable with an RJ11/RJ12 plug: pin 1 TXD, 5 RXD, 6 GND. Pin 3 must float.
  - Don't power the ESP from pin 2 ([docs](https://github.com/syssi/esphome-votronic/blob/4.1.0/votronic_display_link.md)).
  - Whether a level converter is needed is open: [issue #115](https://github.com/syssi/esphome-votronic/issues/115) measured 4.6–4.8 V on some pins.
- **Plain MQTT:** every example ships an `mqtt:` block ([example](https://github.com/syssi/esphome-votronic/blob/4.1.0/esp32-ble-example.yaml)).
- Other Votronic projects are small and mostly stale:
  - [heeplr/votronic](https://github.com/heeplr/votronic): last commit 2023;
  - Home Assistant-only integrations such as [rb2602/votronic-ble](https://github.com/rb2602/votronic-ble).

## Factory power centres: Schaudt EBL, CI-BUS, CBE, Nordelettronica, Büttner

Many factory-built motorhomes have a central power block with its own panel instead of separate battery monitors. **None of these has a maintained open-source reader that publishes its power data to MQTT.**

- **Schaudt Elektroblock** (now Lippert / LCI):
  - What the EBL 501/502 with LT 501 panel shows:
    - Leisure and Starter battery voltage, only in 4 LED steps;
    - a "Netzkontrolle" LED when 230 V is present;
    - no current and no SoC ([LT 501 manual](https://www.poessl-group.de/dokumente/bedienungsanleitungen_2025/Schaudt_Lippert/8310501_2025-10-24_lt_501_ba_de.pdf)).
  - The EBL needs its panel: "For operation an LT … control panel must be connected" ([EBL 501/502 manual](https://www.poessl-group.de/dokumente/bedienungsanleitungen_2025/Schaudt_Lippert/8110322_2025-10-28_ebl501ebl502_ba_de.pdf)).
  - Open source:
    - [Sharki-66/womo-home-esp32](https://github.com/Sharki-66/womo-home-esp32) replaces the LT 45x panel and reads battery voltages and shore power from the EBL's panel cable. It has 0 stars and no MQTT.
    - Other projects are hardware only ([camper_interface_pca](https://github.com/TomOudeNijhuis/camper_interface_pca), [raspi-ebl-hat](https://github.com/ephraim/raspi-ebl-hat)).
- **CI-BUS:**
  - The caravan-industry bus, run by the CIVD. Partners include Truma, Alde, Dometic, Votronic, Büttner, Hymer and LCI/Schaudt ([CIVD](https://civd.de/?p=21711)).
  - "This bus specification isn't publicly available" ([Elektor Labs](https://www.elektormagazine.com/labs/ci-bus-sniffer)).
  - Open-source CI-BUS readers are almost all Truma heater emulators:
    - [danielfett/inetbox.py](https://github.com/danielfett/inetbox.py/tree/v0.4) (v0.4, MQTT) gives only the panel's supply voltage as power data;
    - [esphome-truma_inetbox](https://github.com/Fabian-Schmidt/esphome-truma_inetbox) has had no commit since 2024-04-08.
  - One project reads Votronic charge current and solar power from CI-BUS: [flottes/linbus-homeassistant](https://github.com/flottes/linbus-homeassistant) (1 star, single date 2026-07-06).
- **Hymer Connect** (Hymer, Bürstner, Dethleffs and other Erwin Hymer Group brands):
  - [Facetti/hymer-connect-ha-ble](https://github.com/Facetti/hymer-connect-ha-ble) exposes:
    - battery V, I and SoC;
    - chassis battery;
    - charger status;
    - "shoreline connected".
  - But it is a Home Assistant integration, not MQTT, has 1 star, and its first setup needs internet.
- **CBE / Nordelettronica** (Italian-built motorhomes):
  - CBE's ONDA app needs a dealer-fitted interface ([App Store](https://apps.apple.com/fr/app/cbe-cl-bus/id1521429417)).
  - Nordelettronica panels talk RS-485 at 38400 baud, with battery voltages and a mains flag ([Ehuntabi protocol notes](https://github.com/Ehuntabi/nordelettronica-ne185-rs485)).
  - Readers are small and without MQTT, e.g. [class142/ne-rs485](https://github.com/class142/ne-rs485) (9 stars).
- **Büttner MT battery computers:** the MT 5000iQ manual mentions no Bluetooth, app or bus ([manual](https://media.dometic.com/externalassets/08-0803-080313-080313002_9620000218_93156.pdf)). I found no open-source reader.
- **Fitting:**
  - Tapping a panel cable needs voltage dividers into an ADC.
  - Listening on a bus needs a LIN or RS-485 transceiver.
  - Sending on a bus that already has a master (the factory panel) risks collisions. One Nordelettronica project stays receive-only for that reason ([Smando87/ne274](https://github.com/Smando87/ne274)).

## Lithium BMS over Bluetooth

### What it gives

- Leisure battery SoC, voltage, net current ("positive while charging"), cell voltages and temperatures ([BMS_BLE-HA README](https://github.com/patman15/BMS_BLE-HA/blob/bf29d21846eb/README.md)).
- Nothing for the Starter battery, solar or Shore power.

### Software

- **[syssi/esphome-jk-bms](https://github.com/syssi/esphome-jk-bms/releases/tag/3.1.0)** (JK BMS):
  - Apache-2.0, 1,059 stars, 3.1.0 on 2026-11-20.
  - Reads BLE or UART.
  - Its example says: "If you don't use Home Assistant please remove this `api` section and uncomment the `mqtt` component!" ([example](https://github.com/syssi/esphome-jk-bms/blob/3.1.0/esp32-ble-example.yaml)).
- **[syssi/esphome-jbd-bms](https://github.com/syssi/esphome-jbd-bms/releases/tag/2.6.0)** (JBD / Xiaoxiang / Overkill):
  - Apache-2.0, 267 stars, 2.6.0 on 2026-11-21. BLE, UART or RS485.
  - Lists **Liontron** LX batteries and Epoch ([README](https://github.com/syssi/esphome-jbd-bms/blob/a2a3bbf4871c/README.md)).
- **Daly:**
  - [syssi/esphome-daly-bms](https://github.com/syssi/esphome-daly-bms/blob/173f6f770939/README.md) for BLE: 51 stars, 1.5.0 on 2026-11-21, H/K/M/S series only.
  - ESPHome's built-in [`daly_bms`](https://esphome.io/components/sensor/daly_bms/) for UART.
- **[fl4p/batmon-ha](https://github.com/fl4p/batmon-ha/blob/fbedfbdc4cd6/doc/Standalone.md)** (Python):
  - MIT, 537 stars, last commit 2026-11-24.
  - "It can also run without HA on Linux": a venv plus a systemd unit on the Pi, using the Pi's own Bluetooth.
  - Publishes plain MQTT JSON with `mqtt_json_topics` ([README](https://github.com/fl4p/batmon-ha/blob/fbedfbdc4cd6/README.md)).
  - Supports JK, Daly, JBD, LiTime, Supervolt, Renogy, Offgridtec, BM2/BM6, the Victron SmartShunt and more.
  - It sends anonymized telemetry by default; `telemetry: false` turns it off ([Telemetry.md](https://github.com/fl4p/batmon-ha/blob/fbedfbdc4cd6/doc/Telemetry.md)).
- **[patman15/BMS_BLE-HA](https://github.com/patman15/BMS_BLE-HA/blob/bf29d21846eb/README.md)**:
  - Covers the widest list of brands, including Ective, Super B, Büttner Tempra and Bulltron.
  - It is Home Assistant-only. Its library, [aiobmsble](https://pypi.org/project/aiobmsble/0.33.0/), runs without HA but has no MQTT output and needs Python ≥ 3.12.

### Limits

- **One connection at a time:** the reader and the phone app compete for the BMS. batmon's `keep_alive`: "your phone app can't connect while the add-on runs" ([batmon README](https://github.com/fl4p/batmon-ha/blob/fbedfbdc4cd6/README.md)). The JK example adds a switch that frees the BMS for the app ([example](https://github.com/syssi/esphome-jk-bms/blob/3.1.0/esp32-ble-example.yaml)).
- **Readers connect; none listen passively.** ESPHome's `ble_client` supports "a maximum of three devices" per ESP32 ([ESPHome](https://esphome.io/components/ble_client/)).
- **The Pi's own Bluetooth:** batmon says "Raspberry Pi 4 onboard Bluetooth with WiFi on can be unstable; disabling WiFi helps" ([README](https://github.com/fl4p/batmon-ha/blob/fbedfbdc4cd6/README.md), [issue #42](https://github.com/fl4p/batmon-ha/issues/42)).
- **Victron Smart Lithium batteries** aren't read directly. They require a Victron BMS (VE.Bus BMS, smallBMS, Lynx Smart BMS…) ([Victron](https://www.victronenergy.com/batteries/lithium-battery-12-8v)), so they fall under the Victron families.

## Budget solar controllers and shunts

- **Renogy** (controllers with BT-1/BT-2 modules, Renogy Smart Shunt):
  - **[cyrils/renogy-bt](https://github.com/cyrils/renogy-bt/blob/82222a0d3784/README.md)**:
    - GPL-3.0, 143 stars, v4.2 on 2026-08-09.
    - Python on the Pi with a built-in `[mqtt]` output ([config.ini](https://github.com/cyrils/renogy-bt/blob/v4.2/config.ini)).
    - Its Smart Shunt support (marked experimental) includes `starter_battery_voltage` ([ShuntClient.py](https://github.com/cyrils/renogy-bt/blob/v4.2/renogybt/ShuntClient.py)).
  - BT-1/BT-2 cost €39.99 each at [Renogy DE](https://de.renogy.com/) (shown as unavailable).
- **EPEver Tracer** (RS485 Modbus):
  - ESPHome's device page uses `modbus_controller` on an ESP32 ([devices.esphome.io](https://devices.esphome.io/devices/epever_mptt_tracer_an)).
  - [softwarecrash/EPEver2MQTT](https://github.com/softwarecrash/EPEver2MQTT/releases/tag/V2.6.0) is ESP8266 firmware with MQTT: V2.6.0 on 2026-08-01, under a non-commercial licence.
  - USB-RS485 adapters cost €3–9 at [TinyTronics](https://www.tinytronics.nl/en/communication-and-signals/serial/rs-485).
- **Junctek KG-F / KH-F** (cheap shunt with display):
  - Readers are stale: [tfyoung/esphome-junctek_kgf](https://github.com/tfyoung/esphome-junctek_kgf) last committed 2023-02-06; [Potoonite/juntek-rs485](https://github.com/Potoonite/juntek-rs485) has 3 stars.
  - The KG-F has **no second voltage input**, so no Starter battery ([manual copy](https://probots.co.in/technical_data/KG140F%20Battery%20Monitor%20_User%20Manual.pdf)).
- **BM2 / BM6 clip-on Bluetooth voltage monitors** (often fitted on a Starter battery):
  - [KrystianD/bm2-battery-monitor](https://github.com/KrystianD/bm2-battery-monitor/blob/494a39c5edfb/apps/bm2_mqtt.py) has a plain-MQTT sender (89 stars, last commit 2026-10-13). batmon-ha reads both.
  - They need a connection; passive listening gives only a percentage ([Theengs decoder](https://github.com/theengs/decoder/blob/development/src/devices/BM2_json.h)).
  - Price: €26–28 (_snippet_).

## DIY DC sensing on an ESP32

### Leisure battery voltage and current

- **INA226** with an external shunt, through ESPHome's [`ina226`](https://esphome.io/components/sensor/ina226/) (settings `shunt_resistance` and `max_current`).
- The chip's limits, from the [TI datasheet](https://www.ti.com/lit/ds/symlink/ina226.pdf):
  - shunt input ±81.92 mV;
  - bus voltage 0–36 V;
  - high-side or low-side sensing.
- A 100 A / 75 mV shunt (0.75 mΩ) fits inside that shunt range (my arithmetic).
- **INA228** (ESPHome [`ina2xx`](https://esphome.io/components/sensor/ina2xx/)):
  - bus up to 85 V;
  - an on-chip charge accumulator in Ah ([TI](https://www.ti.com/product/INA228)).

### State of charge

- **ESPHome has no battery SoC component** ([component index](https://esphome.io/components/)). The [`integration`](https://esphome.io/components/sensor/integration/) sensor can sum current over time, and can be reset or set from an action.
- Why counting alone drifts, in Victron's words: SoC "must self-synchronise regularly with the true state of charge of the battery", or it "will start to drift over time" ([SmartShunt manual](https://www.victronenergy.com/media/pg/SmartShunt/en/operation.html)). A DIY build would need its own synchronisation rules.

### Starter battery voltage

- A voltage divider into the ESP32's ADC ([ESPHome `adc`](https://esphome.io/components/sensor/adc/)) or into an ADS1115 ([ESPHome `ads1115`](https://esphome.io/components/sensor/ads1115/)).
- After calibration, the ESP32 ADC is good to ±60 mV at the highest attenuation ([Espressif datasheet](https://www.espressif.com/sites/default/files/documentation/esp32_datasheet_en.pdf)). That is roughly ±0.4 V at the battery after a 6:1 divider (my arithmetic).

### Parts

All prices from TinyTronics unless noted:

| Part | Price | Source |
|---|---|---|
| ESP32 board | €9.00 | [TinyTronics](https://www.tinytronics.nl/en/development-boards/microcontroller-boards/with-wi-fi/esp32-wifi-and-bluetooth-board-cp2102) |
| INA226 module | €6.50 | [TinyTronics](https://www.tinytronics.nl/en/sensors/current-voltage/ina226-i2c-dc-current-and-voltage-meter-20a-module) |
| ADS1115 module | €5.50 | [TinyTronics](https://www.tinytronics.nl/en/sensors/current-voltage/ads1115-adc-module-16-bit-i2c-4-channels) |
| 12 V to 5 V buck converter | €3.00 | [TinyTronics](https://www.tinytronics.nl/en/power/voltage-converters/buck-(step-down)-converters/dc-dc-step-down-buck-converter-1.5a-5v-output) |
| 100 A / 75 mV shunt, HOBUT ±1 % | €60.17 (_snippet_) | [RS](https://nl.rs-online.com/web/p/shunts/0313788) |
| 100 A / 75 mV shunt, generic | about $16–21 (_snippet_) | — |

Whether the INA226 module's onboard 2 mΩ shunt must be removed to use an external one is _unconfirmed_.

### Solar

- A second INA226 on the controller-to-battery side, which stays within 36 V.
- Or an INA228 on the panel side, which can go up to 85 V. Applying the datasheet figures here is my reasoning.

### Fitting

- The shunt goes in the Leisure battery's main negative, so every load and charger current passes through it. This is high-current work at the battery.
- The ESP needs its own 12 V to 5 V supply.

## Shore power meters

- **Shelly** (no custom firmware):
  - Gen2+ devices have local MQTT built in. They publish `<id>/online` with a last will of `false`, and their status under `<prefix>/status/…` ([Shelly MQTT API](https://shelly-api-docs.shelly.cloud/gen2/ComponentsAndServices/Mqtt)).
  - They work "standalone in a local Wi-Fi network" without the cloud ([Pro EM-50 guide](https://kb.shelly.cloud/__attachments/a_fa904717ad00450ab2f8dadafb26e0ebcb97f7d454033946e31e01b6c715dc23/Shelly%20Pro%20EM-50%20multilingual%20printed%20user%20and%20safety%20guide.pdf?cb=0d7dd069509e49ef74f43f687af93063)).
  - **Shelly EM Gen3:** clamp up to 80 A. Reports voltage, current, power, PF and frequency ([KB](https://kb.shelly.cloud/knowledge-base/shelly-em-gen3), [EM1 API](https://shelly-api-docs.shelly.cloud/gen2/ComponentsAndServices/EM1)). €58.90 list, €44.18 on sale on 2026-11-29 (Shelly DE store).
  - **Shelly Pro EM-50:** DIN rail ([KB](https://kb.shelly.cloud/knowledge-base/shelly-pro-em-50)). €101.90 list, €71.33 on sale.
- **Zigbee DIN-rail meters through the Zigbee2MQTT Lars already runs:**
  - Examples: the TOMZN DDS238-1-Z1 ([Z2M](https://www.zigbee2mqtt.io/devices/DDS238-1-Z1.html)) and the Tongou TO-Q-SYS-JZT ([Z2M](https://www.zigbee2mqtt.io/devices/TO-Q-SYS-JZT.html)). Both report voltage, current, power and energy.
  - Readings land on `zigbee2mqtt/<name>` with no new software.
  - About €35 (_snippet_).
  - Zigbee2MQTT releases monthly; latest 2.14.3 on 2026-11-01 ([release](https://github.com/Koenkk/zigbee2mqtt/releases/tag/2.14.3)).
- **PZEM-004T v3 on an ESP:**
  - ESPHome [`pzemac`](https://esphome.io/components/sensor/pzemac/) reads voltage, current, power, energy, frequency and power factor.
  - It warns that the meter is "powered from AC side and it has to be on during startup of ESPHome device, otherwise measure results won't be visible". That matters for a reading that is about Shore power coming and going; whether it recovers later is _unconfirmed_.
  - The 10 A version costs €8.83 ([LaskaKit](https://www.laskakit.cz/en/pzem-004t-230v-jednofazovy-wattmetr/)); the 100 A version with a current transformer about €26 (_snippet_).
- **Eastron SDM120-Modbus:**
  - A 1-module DIN meter, MID certified ([Eastron](https://www.eastroneurope.com/products/view/sdm120modbus)).
  - Read via RS485 with ESPHome [`sdm_meter`](https://esphome.io/components/sensor/sdm_meter/).
  - €47.97 at [TapHome](https://hardware.taphome.com/en/electric-meter/).
- **"Connected" only:** a 230 V optocoupler detection module into an ESP input ([example module](https://www.oomipood.ee/en/product/ttlac220_vorgupinge_andur_optroniga_ttl)). Any of the meters above also shows it, as voltage above zero.
- **Fitting:** Shelly's guides say installation "has to be performed with caution, by a qualified electrician" ([Pro EM-50 guide](https://kb.shelly.cloud/__attachments/a_fa904717ad00450ab2f8dadafb26e0ebcb97f7d454033946e31e01b6c715dc23/Shelly%20Pro%20EM-50%20multilingual%20printed%20user%20and%20safety%20guide.pdf?cb=0d7dd069509e49ef74f43f687af93063)). Where it goes in Lars's 230 V installation (after the inlet and RCD) is my reasoning; I found no camper-specific source.

## Across families

- **ESPHome and plain MQTT:**
  - The [`mqtt:` component](https://esphome.io/components/mqtt/) publishes to `<prefix>/<component type>/<name>/state`, with a retained `online` / `offline` status topic.
  - Home Assistant discovery is on by default and can be switched off.
  - Without Home Assistant you "must remove the `api:` configuration or set `reboot_timeout: 0s`, otherwise the ESP will reboot every 15 minutes".
  - ESPHome is very active: 2026.11.1 on 2026-11-25 ([release](https://github.com/esphome/esphome/releases/tag/2026.11.1)). The fast pace cuts both ways: esphome-victron_ble broke on 2026.11.0.
  - Lars's current ESP firmware is an Arduino sketch, so ESPHome would be a new toolchain.
- **Bluetooth needs an ESP32 or the Pi.** ESPHome's BLE components are ESP32-only ([`esp32_ble_tracker`](https://esphome.io/components/esp32_ble_tracker/)), so the Fresh water ESP8266 can't take on a Bluetooth job.
  - On the ESP32, "WiFi and Bluetooth share one radio", and the BLE stack "consumes a significant amount of RAM" ([same page](https://esphome.io/components/esp32_ble_tracker/)).
  - On the Pi 4, Wi-Fi and Bluetooth are one radio module ([Raspberry Pi docs](https://github.com/raspberrypi/documentation/blob/9528dca178f2f8cc158ad173a2045cad08373e8c/documentation/asciidoc/computers/sbcs/sbc-models.adoc)), and batmon reports instability with Wi-Fi on (see [Limits](#limits)).
- **Python on the Pi:**
  - victron-ble2mqtt and aiobmsble need Python ≥ 3.12.
  - Debian Bookworm, the base of Raspberry Pi OS Bookworm, ships 3.11.2 ([Debian](https://packages.debian.org/bookworm/python3)). Trixie ships 3.13.5 ([Debian](https://packages.debian.org/trixie/python3)).
  - Which release Lars's Pi runs is unknown.
- **No internet in Lars:**
  - Pi-side programs install from PyPI or Docker. ESPHome downloads its toolchain when compiling. Both are fine to do at home before a trip.
  - Hymer Connect needs internet once for its setup ([README](https://github.com/Facetti/hymer-connect-ha-ble)).
  - Victron's GX MQTT works on the local network; VRM is optional ([dbus-flashmq](https://github.com/victronenergy/dbus-flashmq)).

## How the effort was estimated

The effort figures are my own judgement, not from any source. They assume:

- one person who knows the Pi, Mosquitto and MQTT but is new to ESPHome;
- the hardware is already in hand;
- the time covers getting the Readings published on Lars's broker, including a first ESPHome setup where the route needs one.

They exclude:

- 230 V work by an electrician;
- topic design;
- anything on the Dashboard.

Three things push a route to the top of its range:

- the software is stale or narrow, so a small own script is likely;
- a level or isolation question is open;
- the route needs its own SoC logic.

## Open gaps

- **Not run on hardware.** Everything comes from documents and source code.
- **Which family Lars has** is for [Survey Lars's power system, Gray water tank and gas bottles](https://github.com/jensdenbraber/ProjectLars/issues/111).
- **VE.Direct signal level** (3.3 V or 5 V) on the SmartShunt, BMV-712, Orion XS and Smart IP43 is not stated by Victron. It matters only for the ESP route.
- **Victron Instant Readout:**
  - range inside a camper;
  - an official advertisement rate;
  - whether a Blue Smart charger keeps advertising without mains;
  - the AC Charger record layout, which Victron calls "still to be determined";
  - whether the app's connection stops advertising (only third parties say so).
- **GX:** no supported way found to bridge its broker to an external one. Cerbo-S GX status and price.
- **Votronic:**
  - whether the display link needs a level shifter (open [issue #115](https://github.com/syssi/esphome-votronic/issues/115));
  - support for 2026 part numbers;
  - any open reader for the newer CI-Bus displays' Bluetooth.
- **Factory power centres:** the CI-BUS spec is not public. No Schaudt Bluetooth module found. The coexistence risk when reading a bus alongside the factory panel is undocumented.
- **OpenDTU-OnBattery:** whether it runs without Hoymiles hardware.
- **PZEM-004T:** whether it recovers when Shore power appears after the ESP has started.
- **INA226 modules:** whether the onboard shunt must be removed.
- **Prices:**
  - Some are search snippets only: Zigbee DIN meters, BM6, the 100 A PZEM, generic shunts, an ADUM1201 isolator.
  - Victron list prices exclude VAT.
  - Shelly's prices were a sale on the day.
- **Raspberry Pi:** no document on onboard Wi-Fi/BLE coexistence. RAM and CPU use of the Pi-side programs: not measured.
