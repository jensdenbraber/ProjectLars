# Measuring Gray water and LPG levels in a camper

Research for [Measuring Gray water and LPG levels in a camper](https://github.com/jensdenbraber/ProjectLars/issues/113), on the map [Gap inventory for Lars](https://github.com/jensdenbraber/ProjectLars/issues/109).

**Checked:** 2026-11-29. Prices, versions and dates are as of that day. Source code links point at fixed tags or commits so they stay valid.

**Method:** I read vendor product pages and manuals, the projects' own source (at a release tag or a fixed commit), and their docs. **Nothing was run or fitted on hardware.** Prices are retail pages on the day checked, including VAT. Prices for generic parts (ESP boards, converters, cables) are my own rough estimates and are marked _est._ Effort figures are my estimates too: one person who knows the stack, from parts in hand to the Reading arriving on the broker. They leave out waiting for parts and any Dashboard work. Anything I could not confirm is marked _unconfirmed_ and collected under [Open gaps](#open-gaps).

## The question

What are the practical ways to measure (a) the Gray water tank's level and (b) the LPG bottles' level, and how would each reach Lars's MQTT broker? For each option: parts and rough cost, fitting work, reliability in practice, existing open-source software that publishes it to MQTT, and a rough effort. Also: could the Fresh water sensor's design be reused for Gray water?

This maps options only. It doesn't pick one for Lars: what's fitted is for [Survey Lars's power system, Gray water tank and gas bottles](https://github.com/jensdenbraber/ProjectLars/issues/111) to find out. It doesn't design topics or firmware.

## Answer in brief

- **Gray water: about one to two days of work, whichever way.** The cheapest routes reuse the Fresh water sensor's pattern (an ESP on Wi-Fi reading an analog voltage):
  - tapping a probe the tank may already have, or
  - fitting a capacitive probe made for waste water (Votronic, about €78) that outputs a voltage.

  The no-contact routes are a top-mounted waterproof ultrasonic sensor on an ESP (about €15 plus a board), or Mopeka's bottom-mounted Bluetooth sensor (€117). The open-source decoders that publish to MQTT (ESPHome, Theengs) don't handle Mopeka's water sensor, though, so it needs a small bridge of its own. Zigbee ultrasonic tank sensors are supported by Zigbee2MQTT, but they're built for house tanks.
- **LPG: a Mopeka Pro under each steel bottle is the shortest path, about half a day to a day.** It costs about €89 per bottle. The Pi's own Bluetooth with Theengs Gateway, or an ESP32 running ESPHome, publishes it to MQTT, and both projects are actively maintained. A Senso4s scale (€66–89) suits any bottle material, but its open-source decoders are young. Truma LevelControl (about €179) has only a brand-new, unproven reverse-engineered integration. Refillable bottles with a 0–90 Ω sender could be read exactly like the Fresh water sensor. A pressure gauge can't tell how much LPG is left.
- **Reuse of the Fresh water sensor:** the board and firmware pattern carry over to any Gray water sensor that gives a voltage or a resistance. The board's only analog input is already taken, though, and Bluetooth sensors need an ESP32 or the Pi instead.

## The Fresh water sensor today, and what reuse means

What the code in `ProjectLars.Devices` does (`main` @ [`412dfdb`](https://github.com/jensdenbraber/ProjectLars.Devices/tree/412dfdb3df96e52582926908de964211192081ce), last changed 2021-11-01):

- **Board:** a Wemos D1 (ESP8266). CI compiles it for `esp8266:esp8266:d1` ([workflow](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/.github/workflows/embedded_devices.yml)).
- **Measurement:** one analog read of `A0`, mapped linearly from the constants 192 and 0 to 0–100 % ([`WaterTankLevels.ino` L98–L102](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L98-L102), [`config.h` L7, L11–L12](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/config.h#L7-L12)). The constants are named "resistance measured when water tank is empty/full". So the tank sender is most likely a resistive or voltage-output sender behind some divider. Which sender it is, and how it's wired, is not in the repo (_unconfirmed_).
- **Publishing:** JSON with `waterlevel` every ~5 s, retained, through PubSubClient to a hard-coded broker IP. No last will ([`WaterTankLevels.ino` L164–L190](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L164-L190), [`config.h` L4–L5](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/config.h#L4-L5)).
- **Known weaknesses**, from [What data does Lars publish today?](https://github.com/jensdenbraber/ProjectLars/blob/research/lars-mqtt-data-today/research/lars-mqtt-data-today.md#fresh-water-level-esp8266-projectlarsdevices): the value isn't clamped, the direction looks inverted, the topic contains the board's MAC, and a dead sensor looks alive.

What that means for Gray water and LPG:

| Question | Answer | Source |
|---|---|---|
| Can the same firmware pattern read a Gray water sensor? | Yes, if the sensor gives a voltage or a resistance: a capacitive probe with a voltage output, the signal of a probe already fitted, or a resistive sender. Only the scaling constants change. | Fresh water code above. VAN PI, a commercial Pi system for vans, reads exactly these two kinds (capacitive "V" and resistive "Ohm") on analog inputs: [capacitive](https://pekaway.gitbook.io/van-pi-dokumentation/connecting-devices/tanksensoren/kapazitiv-v), [resistive](https://pekaway.gitbook.io/van-pi-dokumentation/connecting-devices/tanksensoren/widerstand-ohm) |
| Can the same board read it? | Not as well as Fresh water. The ESP8266 has one analog pin (`A0`), and it's in use. A second tank needs a second board, or an external ADC chip on the same board (_est._ a few euros). | [ESPHome ADC docs](https://esphome.io/components/sensor/adc/) ("ESP8266: Only pin A0 (GPIO17) can be used") |
| Voltage range | On a D1 mini the board divider scales 3.3 V down to the chip's 1.0 V. Votronic capacitive probes are set to 2.4 V when full, which fits. | [ESPHome ADC docs](https://esphome.io/components/sensor/adc/); [VAN PI capacitive page](https://pekaway.gitbook.io/van-pi-dokumentation/connecting-devices/tanksensoren/kapazitiv-v) |
| Can it read Bluetooth sensors (Mopeka, Senso4s, Truma)? | No. The ESP8266 is a Wi-Fi chip. ESPHome's Bluetooth tracker runs on an ESP32. | [Espressif ESP8266](https://www.espressif.com/en/products/socs/esp8266) ("a … Wi-Fi MCU"); [ESPHome esp32_ble_tracker](https://esphome.io/components/esp32_ble_tracker/) |
| Is the physical Fresh water sender reusable in Gray water? | Unknown, because which sender it is isn't recorded. Waste water's grease and deposits are the risk for anything in contact with it. Vendors sell capacitive probes as "insensitive to dirt and deposits" for that reason. | [Votronic 15-50 K at Reimo](https://www.reimo.com/en/camping-shop/motorhome-caravan-sanitary-water-system-toilets/water-level-indicator/15838/fueling-electrode-15-50k-for-fresh-waste-water-and-septic-tanks) |
| Off-the-shelf alternative to hand-written firmware | ESPHome publishes straight to MQTT without Home Assistant. It sends a retained `online`/`offline` status (birth and last will), and state is retained by default. It has `adc`, `a02yyuw` (ultrasonic), `hx711` (scale) and Mopeka components. | [ESPHome MQTT](https://esphome.io/components/mqtt/); release [2026.11.1](https://github.com/esphome/esphome/releases/tag/2026.11.1) (2026-11-25), monthly releases |

## Gray water

### Comparison

| Option | Parts and rough cost (EUR) | Fitting work | Reliability in practice | Open-source software to MQTT, how maintained | Rough effort to the broker |
|---|---|---|---|---|---|
| **A. Tap a probe the tank already has** | ESP8266 or ESP32 board, _est._ €5–10, plus a 12 V→5 V converter, _est._ €3 | No tank work. Splice into the probe's signal wire near the panel | As good as the existing probe | Fresh water firmware pattern, or ESPHome `adc` → MQTT (active) | **½–1 day**, if the probe outputs a voltage. Unknown for electrode-rod probes driven by a panel |
| **B. Capacitive probe in the tank (Votronic 15-50 K or 30-110 K-FL)** | Probe €77.95 ([Reimo](https://www.reimo.com/en/camping-shop/motorhome-caravan-sanitary-water-system-toilets/water-level-indicator/15838/fueling-electrode-15-50k-for-fresh-waste-water-and-septic-tanks)), plus board and converter, _est._ €10 | 38 mm hole in the tank top. 12/24 V supply and a 3-wire cable. Set the probe's potentiometer so full = 2.4 V. Calibrate full and empty | Vendor: "insensitive to dirt and deposits", for fresh and waste water. The K-FL is not for fecal tanks | Same as A. VAN PI shows the reading method | **1–2 days**, including draining and filling the tank once to calibrate |
| **C. Mopeka Pro Check for water tanks (ultrasonic from below, Bluetooth)** | €117 ([Fritz Berger](https://www.fritz-berger.de/artikel/mopeka-pro-check-sensor-fuer-wassertanks-mit-bluetooth-454153)). Bluetooth bridge: the Pi's own, or an ESP32, _est._ €8 | No hole. Clean the flat tank bottom and glue on the adhesive collar. Needs access under the tank; tank height up to 120 cm | No contact with the water. Mopeka: for "fresh water, grey water", "not suitable for black water". Read quality depends on placement | Home Assistant's `mopeka` integration handles water. **ESPHome and Theengs don't**: ESPHome rejects the water sensor type, and both use propane maths. Python library `mopeka-iot-ble` (MIT, v1.0.0 2026-08) decodes it with water coefficients | **1–2 days**: fitting plus a small bridge script on the Pi |
| **D. Waterproof ultrasonic from the top (DFRobot A02YYUW) on an ESP** | Sensor $15.90 ([DFRobot](https://www.dfrobot.com/product-1935.html)), plus board and converter, _est._ €10 | Hole in the tank top. At least 3 cm between sensor and highest level, and a 60° beam kept clear of walls and fittings | No contact, IP67, ±1 cm. Readings fluctuate, so filtering is advised. Foam, condensation and sloshing while driving are the likely failure modes (_unconfirmed_ for gray tanks) | ESPHome `a02yyuw` (UART version only) → MQTT | **1–2 days** |
| **E. Zigbee ultrasonic tank sensor (Tuya TLC2206, ME201WZ, 872WZ)** | _Unconfirmed_. Shop listings put the Wi-Fi version of the TLC2206 around $50; no reliable price for the Zigbee version | Top mount. Power: the Wi-Fi TLC2206 version ships with a mains adapter (_unconfirmed_ for the Zigbee version and for 12 V) | Built for house water tanks, untested in vehicles here. TLC2206 depth setting 0.1–2 m | **Zigbee2MQTT supports all three natively**, so no firmware (Zigbee2MQTT 2.14.3, 2026-11, monthly) | **½–1 day**, if the power works |
| **F. Pressure probe on the tank bottom (DFRobot KIT0139 type)** | $43.90 ([DFRobot](https://www.dfrobot.com/product-1863.html)), plus a 4–20 mA converter and board, _est._ €15 | Probe down to the tank floor, vent tube kept dry, 12–36 V supply | Sits in the sludge at the bottom. A 0–5 m range at 0.5 % accuracy is ±2.5 cm, coarse for a shallow tank | ESPHome `adc` → MQTT | **1–2 days**. Weakest fit for Gray water |
| **G. Only if a Victron GX is fitted** | — | Resistive sender on a GX tank input, or a Mopeka paired by Bluetooth | — | Venus OS has its own MQTT. Belongs to [Reading a camper's batteries, solar and Shore power from a Pi](https://github.com/jensdenbraber/ProjectLars/issues/112) | Depends on that ticket |

### Detail per option

**A. Tapping an existing probe.** This applies if the Gray water tank already has a probe wired to a control panel. The Votronic capacitive probes output a voltage: VAN PI wires the green "signal" lead to an analog input and expects at most 2.4 V when full ([VAN PI capacitive](https://pekaway.gitbook.io/van-pi-dokumentation/connecting-devices/tanksensoren/kapazitiv-v)). Panels with bare electrode rods are a different matter. How the panel drives the rods decides whether an ESP can read them alongside the panel, and that is _unconfirmed_ per panel. Whether Lars's tank has a probe at all is survey item 8.

**B. Capacitive probe.**
- **Votronic 15-50 K:** capacitive, tank heights 150–500 mm, a "linear, stepless signal", 12/24 V, IP67. Listed for fresh and waste water and septic tanks, and "insensitive to dirt and deposits" ([Reimo listing](https://www.reimo.com/en/camping-shop/motorhome-caravan-sanitary-water-system-toilets/water-level-indicator/15838/fueling-electrode-15-50k-for-fresh-waste-water-and-septic-tanks)).
- **Votronic 30-110 K-FL:** a flexible cable probe for 30–110 cm tall tanks, top mounted through a 38 mm hole. Waste water "suitable", fecal matter "not suitable" ([Votronic](https://www.votronic.de/en/?p=20891)). Its output signal isn't on the page. VAN PI wires its predecessor, the FL (5530), and the 15-50 K (5545) as voltage-output sensors: FL pins 4 (signal), 1 (ground), 5 (V+) ([VAN PI capacitive](https://pekaway.gitbook.io/van-pi-dokumentation/connecting-devices/tanksensoren/kapazitiv-v)). Whether the K-FL's output matches is _unconfirmed_.

**C. Mopeka water sensor.**
- **Product and fitting:** the EU water version is sold for grey and drinking water tanks with a flat bottom, up to 120 cm high. It's glued on with an adhesive collar and runs on a CR2032 battery. Manufacturer listed as Alde Deutschland ([Fritz Berger](https://www.fritz-berger.de/artikel/mopeka-pro-check-sensor-fuer-wassertanks-mit-bluetooth-454153)).
- **Grey yes, black no:** Mopeka says the Pro Check Universal "is designed for fresh water, grey water and other liquid commodities, but is not suitable for black water tanks". Its North American page also warns that "The European and UK Market version of this sensor will not function in this region", so versions are region-specific ([Mopeka](https://mopeka.com/product/mopeka-pro-check-universal-aluminum-plastic-and-poly-tanks/)).
- **Getting it to MQTT is the catch.** Mopeka sends a raw time-of-flight value, and the decoder converts it to millimetres with coefficients for the liquid.
  - **Home Assistant** has a medium setting (Fresh Water, Waste Water, Black Water, …) and lists Pro H2O and Pro Check Universal as supported ([Home Assistant mopeka](https://www.home-assistant.io/integrations/mopeka)). Its library `mopeka-iot-ble` holds the water coefficients and knows sensor type `0x5` "Pro Check H2O" ([parser.py L31–L68](https://github.com/Bluetooth-Devices/mopeka-iot-ble/blob/f47f7c860018551ba2f951afd24eaa35f56b41c3/src/mopeka_iot_ble/parser.py#L31-L68)).
  - **ESPHome** accepts only types `0x3`, `0x6`, `0x8` and `0xC` and logs "Unsupported Sensor Type" for the rest, the water type `0x5` included. It always applies the propane coefficients ([mopeka_pro_check.cpp L9, L55–L61, L125–L131](https://github.com/esphome/esphome/blob/2026.11.1/esphome/components/mopeka_pro_check/mopeka_pro_check.cpp#L55-L61); [enum in .h L12–L19](https://github.com/esphome/esphome/blob/2026.11.1/esphome/components/mopeka_pro_check/mopeka_pro_check.h#L12-L19)). Its docs say "Sensors are calibrated for propane only" ([ESPHome](https://esphome.io/components/sensor/mopeka_pro_check/)).
  - **Theengs Decoder** matches only types `0x03`, `0x06` and `0x0c`, with propane coefficients ([Mopeka_json.h @ v2.5.2](https://github.com/theengs/decoder/blob/v2.5.2/src/devices/Mopeka_json.h)).
  - **So:** which type the EU water sensor reports (`0x5` or `0xC`) is _unconfirmed_, and it decides the route. With `0x5`, the realistic MQTT path is a small script on the Pi using `mopeka-iot-ble`. With `0xC`, ESPHome would read it in `CUSTOM` mode with full and empty distances taken from its own raw readings. That would absorb most of the propane scaling, but not the temperature correction (inference, untested).

**D. Top-down ultrasonic.**
- **A02YYUW:** measures 3–450 cm with a 3 cm blind zone and a 60° beam. 3.3–5 V, UART at 9600 bps, IP67, −15 to 60 °C ([DFRobot wiki SEN0311](https://wiki.dfrobot.com/SEN0311/)). DFRobot gives ±1 cm accuracy, says to leave at least 3 cm above the highest level, and recommends smoothing because the output fluctuates ([product page](https://www.dfrobot.com/product-1935.html)). ESPHome supports only its UART version and recommends filters ([ESPHome a02yyuw](https://esphome.io/components/sensor/a02yyuw/)).
- **Avoid the cheaper JSN-SR04T:** it reads from 25 cm upward ([ESPHome jsn_sr04t](https://esphome.io/components/sensor/jsn_sr04t/)), which could be most of a low under-floor tank.

**E. Zigbee.**
- **What Zigbee2MQTT exposes:** `liquid_level_percent`, `liquid_depth` and `liquid_state` for the Tuya TLC2206 ("ultrasonic water (liquid) level monitor"), ME201WZ and 872WZ ([TLC2206](https://www.zigbee2mqtt.io/devices/TLC2206.html), [ME201WZ](https://www.zigbee2mqtt.io/devices/ME201WZ.html), [872WZ](https://www.zigbee2mqtt.io/devices/872WZ.html); converters at [tuya.ts @ 938f9a6](https://github.com/Koenkk/zigbee-herdsman-converters/blob/938f9a6ba0a8f13fdeb436f8b851eb83b07f2de1/src/devices/tuya.ts#L24826)).
- **What's unknown:** how the ME201WZ and 872WZ measure, their power supply and EU price are not on those pages (_unconfirmed_).
- **Why it appeals for Lars:** Zigbee2MQTT already runs there, so these would need no firmware at all.

**F. Pressure probe.** The KIT0139 is 0–5 m, 4–20 mA, 12–36 V, 0.5 % accuracy, with a 316L membrane and a vent ("air pipe") in the cable ([DFRobot wiki](https://wiki.dfrobot.com/Throw-in_Type_Liquid_Level_Transmitter_SKU_KIT0139)). The vendor lists "water, oil and viscous mash" and says to keep the probe away from the inlet ([product page](https://www.dfrobot.com/product-1863.html)). It gives no guidance for waste water.

**G. Victron GX.** GX devices read resistive senders (European 0–180 Ω, US 240–30 Ω, or custom 0–300 Ω) and Mopeka Pro Check H2O, LPG and Universal over Bluetooth. A 4–20 mA or voltage sender needs a GX Tank 140 ([Victron GX manual, section 6](https://www.victronenergy.com/media/pg/Cerbo_GX/en/connecting-supported-non-victron-products.html)). Only relevant if the survey finds one.

## LPG

A pressure gauge doesn't work for this. LPG supplier ELGAS: "Pressure gauges do **NOT** provide an accurate way to check gas bottle level for LPG … the pressure in an LPG gas bottle remains constant from full until almost empty" ([ELGAS](https://elgas.com.au/blog/353-how-much-gas-is-left-in-the-gas-bottle)). That leaves three principles: ultrasound through the bottle's base, weighing, or a float gauge in refillable bottles.

### Comparison

| Option | Parts and rough cost (EUR) | Fitting work | Reliability in practice | Open-source software to MQTT, how maintained | Rough effort to the broker |
|---|---|---|---|---|---|
| **A. Mopeka Pro / Pro Check Universal (ultrasonic, Bluetooth)** | €88.99 per bottle ([Fritz Berger](https://www.fritz-berger.de/artikel/mopeka-pro-fuellstand-messgeraet-fuer-gasflaschen-mit-bluetooth-444082)). Universal €113. Aluminium bottles add a clamp plate (€12.90) or adhesive frame | Magnet under each steel bottle, with coupling grease. Moves with the bottle at every swap | Needs good contact with a clean base. A read-quality value (0–3) flags bad placement. Not for fiberglass | **Theengs Gateway** on the Pi's own Bluetooth (v1.8.0, 2026-10-13, GPL-3.0) publishes `lvl_cm`. Or **ESPHome** `mopeka_pro_check` on an ESP32 publishes `level` % with presets for European 6, 11 and 14 kg bottles. Both active | **½–1 day** |
| **B. Senso4s PLUS (weighing, Bluetooth)** | €65.86 on offer, normally €89 ([Senso4s](https://www.senso4s.com/product/senso4s-plus/)). One per bottle | Bottle stands on the scale in the locker. Tilt at most 6° | ±1 %. Any bottle material (steel, aluminium, composite). Motion detection while driving. Ex rated for zone 2. AAA batteries, up to 18 months | Home Assistant integration `senso4s_ble` (HACS default, 16 stars, v1.6.0-rc2 2026-10) decodes the broadcasts. An ESPHome YAML for ESP32 exists but is a month old and unproven (0 stars). No direct MQTT bridge | **1–2 days**: ESPHome YAML on an ESP32, or a port to a Pi script |
| **C. Truma LevelControl (ultrasonic, Bluetooth)** | €179 ([Reimo](https://www.reimo.com/en/camping-shop/gas-system-gas-stove-gas-bottles-for-motorhomes-caravans/gas-level-indicator/15717/truma-levelcontrol)). Aluminium bottles add a clamp plate (€30.75) | Magnet under steel bottles, 200–350 mm diameter, 5–33 kg | Not for plastic, refillable or butane bottles. A 2019 magazine test: accurate in ideal conditions, but connection drops, dirt on the pad breaks readings, and the rubber pad can deform | Only one Home Assistant custom integration, reverse-engineered, created 2026-10, 0 stars, no release | **2–4 days**, with real risk the protocol work doesn't hold |
| **D. DIY scale (load cells + HX711 + ESP)** | _est._ €20–40 in parts, plus a platform | Build a stable, fixed platform in the gas locker. Tare per bottle | Depends on the build. Drift, vibration and bottle swaps are the risks. No Ex rating | ESPHome `hx711` with `calibrate_linear` → MQTT | **2–4 days** |
| **E. Refillable bottle with a 0–90 Ω level sender** | Sender about £40 ([LPG Shop](https://lpgshop.co.uk/rotarex-0-90-level-sender-sensor-for-vertical-bottles)) | Only if Lars has refillable bottles (Alugas-type) with a multivalve that takes a sender. Wire to the ESP | A float gauge, the standard method for LPG tanks | Fresh water firmware pattern (resistive into the ADC), or ESPHome `adc` | **~1 day** |
| **F. Zigbee** | — | — | — | **None for bottles.** The one Zigbee2MQTT "tank level monitor" (Sinopé LM4110-ZB) reads North American tank dials. The "propane/LPG gas sensors" are leak alarms | — |
| **G. Only if a Victron GX is fitted** | — | Mopeka paired with the GX | — | Venus OS MQTT. See [Reading a camper's batteries, solar and Shore power from a Pi](https://github.com/jensdenbraber/ProjectLars/issues/112) | Depends on that ticket |

### Detail per option

**A. Mopeka.**
- **Product:** for steel LPG tanks, mounted with magnets, CR2032, "will not work on fiberglass tanks" ([Mopeka Pro Check](https://mopeka.com/product/mopeka-pro-check-sensor/)). EU stock is sold through Alde Deutschland. Accessories include a "Campko V2A" clamp plate for Alugas aluminium bottles and an adhesive frame for curved bases ([Fritz Berger, Mopeka Pro](https://www.fritz-berger.de/artikel/mopeka-pro-fuellstand-messgeraet-fuer-gasflaschen-mit-bluetooth-444082)). The Universal for steel tanks costs €113 and claims 99.5 % accuracy ([Fritz Berger, Universal](https://www.fritz-berger.de/artikel/mopeka-pro-check-universal-bluetooth-gasfuellstandsanzeiger-mit-magnet-fuer-stahlbehaelter-493031)).
- **Route 1, no extra hardware:** the Pi 4 has "Bluetooth 5.0, BLE" built in ([Raspberry Pi](https://www.raspberrypi.com/products/raspberry-pi-4-model-b/)).
  - Theengs Gateway is a BLE-to-MQTT bridge. It installs with pip (in a venv on Debian 12), Docker or snap, and takes the broker host and port as options ([install](https://gateway.theengs.io/install/install.html), [use](https://gateway.theengs.io/use/use.html)). Decoded devices go to `home/TheengsGateway/BTtoMQTT/<MAC>`.
  - Its decoder covers Mopeka "Pro Check (Universal)/BottleCheck" (M1017) and publishes `lvl_cm`, `tempc`, `batt`, `quality`, `sync` and accelerometer values ([Theengs device page](https://decoder.theengs.io/devices/Mopeka.html), [source @ v2.5.2](https://github.com/theengs/decoder/blob/v2.5.2/src/devices/Mopeka_json.h)).
  - Turning centimetres into a percentage needs the bottle's height somewhere downstream.
  - Maintenance: Gateway [v1.8.0](https://github.com/theengs/gateway/releases/tag/v1.8.0) (2026-10-13), Decoder [v2.5.2](https://github.com/theengs/decoder/releases/tag/v2.5.2) (2026-11-26).
- **Route 2, an ESP32 near the bottles:** ESPHome `mopeka_pro_check` supports Pro Check, Pro Plus, Pro Check Universal and Lippert. It has `tank_type: EUROPE_6KG | EUROPE_11KG | EUROPE_14KG`, publishes `level`, `distance`, `temperature`, `battery_level` and `signal_quality`, and ignores reads below a minimum quality ([ESPHome](https://esphome.io/components/sensor/mopeka_pro_check/)). Useful if the Pi's Bluetooth doesn't reach the gas locker.
- **Also an option:** [OpenMQTTGateway](https://github.com/1technophile/OpenMQTTGateway/releases/tag/v1.9.1) (ESP32 firmware, v1.9.1 2026-11-10) builds in the same Theengs decoder, v2.5.0 ([platformio.ini L162](https://github.com/1technophile/OpenMQTTGateway/blob/v1.9.1/platformio.ini#L162)).

**B. Senso4s.**
- **Product** ([Senso4s PLUS](https://www.senso4s.com/product/senso4s-plus/)):
  - weighs with load cells, ±1 %;
  - bottle base 180–320 mm, 3–45 kg in total; steel, aluminium or composite;
  - inclination detection, maximum tilt 6°, motion detection "prevents faulty readings while driving";
  - −10 to +40 °C, IP44, Ex II 3G (zone 2);
  - Bluetooth 4.0 with 20 m range; 3× AAA batteries for up to 18 months.
- **Open source:**
  - [`ksanislo/senso4s_ble`](https://github.com/ksanislo/senso4s_ble/tree/63d7de7d37d232cb0adad303365285d1a105415d) (Apache-2.0) parses gas level, battery and usage mode from the broadcasts. It also makes short active connections for history and for zeroing the scale. It is a Home Assistant integration, not an MQTT bridge.
  - [`JonasO75/Senso4s-ble-reader`](https://github.com/JonasO75/Senso4s-ble-reader/tree/4ea940af2ad509e87f7e8d44b726dc4496f40f64) is an ESPHome configuration that listens passively. It runs on an ESP32 and would publish over ESPHome's MQTT.
  - [`NorbertRoller/Sensos4-BLE-ESP32`](https://github.com/NorbertRoller/Sensos4-BLE-ESP32/tree/19706989ef36989e24652bd2355f7c76a865d3e9) reports two things from use: the scale updates only every 15 minutes when nothing changes, and after a bottle swap the app must be used again.

**C. Truma LevelControl.**
- **Product:** ultrasonic. Magnetic on steel; aluminium needs a clamping sheet. For 5–33 kg, 200–350 mm. "Not suitable" for plastic or refillable bottles, gas tanks or butane. Bluetooth class 2 to the LevelControl app, or into the Truma app with an iNet Box ([Truma](https://www.truma.com/products/gas-supply/gas-measurement-devices/truma-levelcontrol)).
- **In use:** a 2019 Promobil test of five gauges found all within 5 % on an aluminium bottle. The LevelControl's connection dropped repeatedly in long-term use, dirt on the coupling pad made readings fail, and a deformed rubber nipple gave wrong values ([Promobil, 2019-05-15](https://www.promobil.de/zubehoertest/fuenf-gas-fuellstandsmesser-im-test/), a magazine test, not a primary source).
- **Open source:** [`cyclemat/HAOS-Truma-Levelcontrol-Integration`](https://github.com/cyclemat/HAOS-Truma-Levelcontrol-Integration/tree/dc3c164d05d9de7b3509ea5b8d7d3b1acc68a0ed) (GPL-3.0) is the only one found. It reverse-engineers the app's protocol and actively connects to trigger a measurement.

**D. DIY scale.** ESPHome's `hx711` reads a load-cell amplifier over two GPIOs, by default every 60 s, and is calibrated with two known weights through `calibrate_linear` ([ESPHome hx711](https://esphome.io/components/sensor/hx711/)). Commercial scales show the practical issues: Promobil found a plate that shifts when bottles are swapped and needs fixing down, and a −10 °C lower limit without an "Arktic-Kit" ([Promobil](https://www.promobil.de/zubehoertest/fuenf-gas-fuellstandsmesser-im-test/)). Senso4s carries an Ex rating for zone 2; a DIY board has none. Whether that matters for Lars's gas locker wasn't researched.

**E. Refillable bottles.** Alugas and composite bottles with separate fill and outlet can take a Rotarex 0–90 Ω sender ([LPG Shop](https://lpgshop.co.uk/rotarex-0-90-level-sender-sensor-for-vertical-bottles)). VAN PI reads it exactly like a resistive water sender ([VAN PI Alugas](https://pekaway.gitbook.io/van-pi-dokumentation/integration/alugas-livello-hardware)). Sources disagree on the direction: VAN PI says 0 Ω is full, shops say 0 Ω is empty. Measure before calibrating.

**F. Zigbee.** In Zigbee2MQTT's converters, "Tank level monitor" is the Sinopé LM4110-ZB ([sinope.ts L2366–L2376](https://github.com/Koenkk/zigbee-herdsman-converters/blob/938f9a6ba0a8f13fdeb436f8b851eb83b07f2de1/src/devices/sinope.ts#L2366-L2376)). Sinopé sells it for propane tanks fitted with an R3D dial, and says it is not compatible with small 20 lb BBQ cylinders ([Sinopé](https://www.sinopetech.com/us/products/specialized-control/tank-level-monitor-lm4110-zb-zigbee/)). "Propane gas sensor" (GS SGPHM-I1) is an IAS gas alarm ([gs.ts L26–L31](https://github.com/Koenkk/zigbee-herdsman-converters/blob/938f9a6ba0a8f13fdeb436f8b851eb83b07f2de1/src/devices/gs.ts#L26-L31)). No device fits European bottles.

**Other products found, no open-source route:** E-Trailer E-Gaslevel (€130, magnet on steel, own app) ([Reimo](https://reimo.com/en/camping-shop/caravan-security-motorhome-security-campervan-security/tyre-pressure-monitoring/72125/e-gaslevel-gas-level-sensor)).

## Facts the survey would settle

These decide which row applies. Most are already in [Survey Lars's power system, Gray water tank and gas bottles](https://github.com/jensdenbraber/ProjectLars/issues/111); a few go further.

- **Gray water:**
  - Tank height inside: whether the top 25 cm blind zone rules out cheap ultrasonics, and whether it is under 120 cm for Mopeka.
  - Whether the underside is flat and reachable.
  - Whether the top has room for a 38 mm hole.
- **Existing probe:** make and model, and what feeds it. A Votronic capacitive probe gives a voltage, which is easy. Electrode rods on a panel are uncertain.
- **Fresh water sender:** what kind of sender sits in the Fresh water tank, and how it's wired to the ESP. This says whether the same sender type would survive Gray water.
- **Bottles:**
  - steel, aluminium or composite (composite rules out Mopeka and Truma);
  - exchange or refillable, and if refillable, whether the valve takes a 0–90 Ω sender;
  - the base diameter.
- **Distance from the gas locker and the tank to the Pi,** and whether metal is in the way. This decides between the Pi's own Bluetooth and an ESP32 nearby.
- **A 12 V feed near the tank and the gas locker,** for an ESP.
- **Whether a Victron GX device** or a Truma iNet Box is already fitted.

## Open gaps

- **Not run on hardware.** Nothing was fitted, flashed or measured. Behaviour comes from vendor pages and from reading source at the cited versions.
- **Which Bluetooth type the EU Mopeka water sensor reports** (`0x5` "H2O" or `0xC` "Universal"). It decides whether ESPHome or Theengs can read it at all. Also, whether the EU-region firmware broadcasts the same format as the North American one.
- **Bluetooth range** from Lars's gas locker and from under the floor to the Pi. Senso4s states 20 m; Mopeka's and Truma's pages give no figure. None of these is measured through a camper's floor or locker.
- **Whether the Pi 4's built-in Bluetooth works well beside the Wi-Fi and the Zigbee dongle** that Lars already uses.
- **Zigbee ultrasonic sensors:** EU price, power supply (mains adapter or 12 V) and blind zone are not stated on the Zigbee2MQTT pages.
- **Gray water in practice:** no primary source quantifies how ultrasonic sensors fare against foam and condensation in camper gray tanks, or how long capacitive probes stay accurate in them. The vendor claims are cited as claims.
- **Truma LevelControl protocol:** only one reverse-engineered integration exists, and it isn't proven over time.
- **Senso4s long-term:** the ESPHome reader is a month old. Its update interval (15 minutes when idle) comes from one community README.
- **Gas-locker electrics:** whether fitting DIY electronics in the locker is acceptable wasn't researched.
- **Prices** are single retailers on one day. Generic parts are estimates.
- **Not examined further:** [Garnet SeeLevel](https://github.com/j9brown/esphome-seelevel) (external strip senders, mainly North American, with an ESPHome component), Votronic's external "FL" sensors, Simarine's radar tank sensor, and [VAN PI](https://github.com/Pekaway/VAN_PI) as a complete alternative system.
