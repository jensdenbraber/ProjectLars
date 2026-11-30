# Keeping Zigbee2MQTT and Mosquitto data across a reflash

Research for [Keeping Zigbee2MQTT and Mosquitto data across a reflash](https://github.com/jensdenbraber/ProjectLars/issues/132), on the map [One repo and a Pi image for Lars's software](https://github.com/jensdenbraber/ProjectLars/issues/129). It maps options for [Pi data that survives a reflash](https://github.com/jensdenbraber/ProjectLars/issues/139) and [Mosquitto and Zigbee2MQTT configuration in pi/](https://github.com/jensdenbraber/ProjectLars/issues/143). It designs nothing and picks no winner.

**Checked:** 2026-11-30. Versions, dates and line numbers are as of that day. Source links point at fixed tags or commits where the source has them.

**Method:**

- Read the source of **Zigbee2MQTT 2.14.3** (latest release, 2026-11-01) and of the **zigbee-herdsman 11.2.0** it pins ([`package.json` L60](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/package.json#L60)), plus the Zigbee2MQTT docs at [`92ae15e`](https://github.com/Koenkk/zigbee2mqtt.io/tree/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs) and the WindFront frontend at [`eedbc73`](https://github.com/Nerivec/zigbee2mqtt-windfront/tree/eedbc739829fa2eb2e9ce2a167081169c3d8f5f0).
- Read Mosquitto's man page and source at **2.0.21** (Debian trixie) and **2.1.4** (latest, 2026-11-17), the [ChangeLog](https://mosquitto.org/ChangeLog.txt), Debian's packaging of 2.0.21-1, and the mosquitto.org apt repo for trixie.
- Read **pi-gen** at tag [`2026-11-30-raspios-trixie-arm64`](https://github.com/RPi-Distro/pi-gen/tree/2026-11-30-raspios-trixie-arm64), `raspberrypi-sys-mods` (branch `pios/trixie`, [`15fa448`](https://github.com/RPi-Distro/raspberrypi-sys-mods/tree/15fa44812659b8cfab0b8605ac2b525c1277ff51)), `rpi-cloud-init-mods`, `raspi-config` (trixie, [`22cea75`](https://github.com/RPi-Distro/raspi-config/tree/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02)), Raspberry Pi Imager **v2.0.12** (latest stable), and the Raspberry Pi documentation at [`fe7c672`](https://github.com/raspberrypi/documentation/tree/fe7c672593752469d928e89f8d87d99bb6bc0a25).
- Read the systemd, OpenSSH, NetworkManager, SQLite and Debian `overlayroot` docs cited below.
- **Nothing was run on Lars's Pi**, and nothing was run against a real Zigbee adapter. Anything not read in a source is marked _inference_. Gaps are collected under [Open gaps](#open-gaps).

## The question

- **(a) Zigbee2MQTT:** what its data directory holds, which of it must be kept so paired Sensors keep working without re-pairing, and how to restore it on a fresh install. What lives in the coordinator adapter itself. Which configuration values are secret.
- **(b) Mosquitto:** persistence, retained messages, the autosave interval, and what a power cut does. Whether History (retained MQTT series, [ADR 0002](https://github.com/jensdenbraber/ProjectLars/blob/docs/adr-0002-history-retained-mqtt/docs/adr/0002-history-as-retained-mqtt-series.md)) survives only through Mosquitto's persistence.
- **(c) Where data can live** so a reflash doesn't wipe it: a partition on the SD card, a USB stick or SSD, or backup and restore. How a pi-gen image would mount a data partition, and what the first-boot root resize does.
- **(d) Other small files that are state:** the pin mapping, SSH host keys, the Pi's last saved time.

## Answer in brief

- **A Zigbee network lives in two places: the adapter and Zigbee2MQTT's data directory.** The adapter (a separate USB device) holds the network key, PAN IDs, channel, frame counters and link keys. The data directory holds `configuration.yaml`, the device database `database.db`, the adapter backup `coordinator_backup.json` and a state cache. Reflashing the SD card doesn't touch the adapter (_inference_: it's separate hardware).
- **Keeping the whole data directory is what avoids re-pairing.** Zigbee2MQTT's own FAQ says to copy the data directory when moving to another system.
  - **The network key, PAN ID and extended PAN ID in `configuration.yaml` must match the adapter.** If they don't, Zigbee2MQTT re-forms the network on the adapter, and every Sensor must be paired again. A fresh `configuration.yaml` with `GENERATE` (what onboarding writes) does exactly that. Z-Stack refuses to start only when a matching `coordinator_backup.json` is present.
  - **Losing `database.db` alone also costs every Sensor.** Messages from devices not in the database are skipped. In practice each Sensor has to be paired again (_inference_ from source).
  - **`configuration.yaml` is partly state.** Zigbee2MQTT adds every paired device to it (the `devices:` section with friendly names, which set the MQTT topics) and rewrites it at every start. The `devices:` section can move to its own file, and the network key can move to a `!secret` file.
- **Mosquitto keeps retained messages across a restart only with persistence on.** Debian's package turns it on (`/var/lib/mosquitto/`). The built-in store is rewritten whole every 30 minutes by default and on a clean stop, atomically. So a power cut loses at most the changes since the last save. Mosquitto 2.1 (from mosquitto.org, not Debian trixie) adds an SQLite store that commits every 5 seconds.
- **History survives a reflash through Mosquitto only if the History service keeps no copy of its own** (_inference_). The Dashboard gets History only as retained messages. If Lars's History service (off-map, not designed) keeps its own 7 days, the broker's copy is a cache it refills within 5 or 30 minutes. If it doesn't, the broker's persistence file is History's only copy.
- **Nothing on the SD card survives a whole-card reflash.** Raspberry Pi Imager zeroes the first and last megabyte, then writes the image from the start, so the partition table becomes the image's. The first boot then grows the root partition to the end of the card. A data partition on the card helps only if updates don't rewrite the whole card (decided in [Updating Lars's Pi: in place or by reflash](https://github.com/jensdenbraber/ProjectLars/issues/138)), or as the writable part beside a read-only overlay root.
- **A USB stick or SSD survives a reflash** (_inference_: Imager writes only the card chosen). It's mounted by label or UUID with `nofail`. The services that own the data must not start without it, or they'd start empty and Zigbee2MQTT could re-form the network.
- **Backup and restore by hand works today without new software.** Zigbee2MQTT's frontend downloads a zip of its data directory (logs excluded) in any browser, so on a Phone too. There's no restore button: files go back over SSH, as do Mosquitto's file and the pin mapping.
- **Small state:** every flash makes **new SSH host keys** (a first-boot service deletes and regenerates them), so a laptop refuses to connect until the old key is removed. **The clock** resumes from a file whose date the image sets at build time. The **pin mapping** goes wherever the other data goes.

## (a) Zigbee2MQTT

### What the data directory holds

The data directory is `data/` inside the install, or the path in the `ZIGBEE2MQTT_DATA` environment variable ([`data.ts` L3–L5](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/data.ts#L3-L5)). With Docker it's the volume at `/app/data` ([docker docs L40–L51](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/installation/02_docker.md?plain=1#L40-L51)). "The `data` directory and the `configuration.yaml` has to be writeable" ([configuration docs L12](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/configuration/README.md?plain=1#L12)).

| File | Holds | Written | If lost |
|---|---|---|---|
| `configuration.yaml` | Settings: MQTT server and base topic, serial port, adapter type, frontend, **network key, PAN ID, extended PAN ID, channel**. Also the **`devices:` and `groups:` sections** with each device's friendly name and options, a `version` for migrations, and an `onboarding` flag | By Zigbee2MQTT at every start (applying `ZIGBEE2MQTT_CONFIG_*` variables), when a device is paired (added under `devices:`), when `GENERATE` is replaced, and on changes from the frontend or the MQTT API. Overwritten in place with a YAML dump | Network parameters must be re-entered exactly, or the network is re-formed (see below). Friendly names fall back to IEEE addresses, so Sensor topics change (_inference_) |
| `database.db` | One JSON line per device and group: what each device is, its endpoints and clusters, the interview result | Immediately when a device is added, every 5 minutes, and on stop. Written to `.tmp`, `fsync`ed, renamed | Every Sensor is unknown and its messages are skipped |
| `coordinator_backup.json` | The adapter's network in the "open coordinator backup" format: network key, PAN IDs, channel, frame counter, coordinator IEEE address, and each device's address and link key | At start if missing, once a day, and on stop. Written to `.tmp`, renamed (no `fsync`) | Nothing at once. Without it, a replaced or wiped adapter can't be restored |
| `state.json` | Last known state of each device (the cache behind `cache_state`) | Every 5 minutes and on stop, overwritten in place | Last values are unknown until each Sensor reports again |
| `database.db.backup` | A copy of `database.db` | Only when the network is re-formed | Nothing |
| `configuration_backup_v*.yaml`, `migration-*.log` | Copies and notes from automatic settings migrations (since 2.0.0) | On version upgrades | Nothing |
| `log/` | Logs, one timestamped folder per start (10 kept by default) | Continuously | Nothing |
| `devices.yaml`, `groups.yaml`, `secret.yaml`, `stack_config.json` | Only if configured: devices and groups split out, a secret referenced with `!`, Ember stack tuning | As `configuration.yaml` | As the part of `configuration.yaml` they replace |

Sources: [`zigbee.ts` L37–L46](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/zigbee.ts#L37-L46) (file names); [`settings.ts` L206–L262](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/settings.ts#L206-L262) (`write()`, environment variables applied at L239, `!secret` targets at L241–L259); [`onboarding.ts` L261–L316](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/onboarding.ts#L261-L316) ("trigger initial writing of `ZIGBEE2MQTT_CONFIG_*` ENVs" on every start); [`yaml.ts` L39–L45](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/yaml.ts#L39-L45) (`writeFileSync` of a `js-yaml` dump); [`settings.ts` L565–L581](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/settings.ts#L565-L581) and [`device.ts` L93–L97](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/model/device.ts#L93-L97) (every resolved device is added to `devices:`); [devices docs L7](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/configuration/devices-groups.md?plain=1#L7) and [L182–L205](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/configuration/devices-groups.md?plain=1#L182-L205); [MQTT topics docs](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/usage/mqtt_topics_and_messages.md?plain=1#L10-L12) ("The `FRIENDLY_NAME` is the IEEE-address or, if defined, the `friendly_name`"); herdsman [`database.ts` L96–L123](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/controller/database.ts#L96-L123); [`controller.ts` L186–L202, L241–L245, L479–L490](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/controller/controller.ts#L186-L245); [`backup-storage-unified.ts`](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/models/backup-storage-unified.ts); [`state.ts` L9, L71–L105](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/state.ts#L71-L105); [configuration update docs](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/configuration/configuration-update.md?plain=1#L7-L9); [`settings.ts` L95–L102](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/settings.ts#L95-L102) (log defaults); [Ember docs](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/adapters/emberznet.md?plain=1#L497) (`stack_config.json`).

A `js-yaml` dump keeps no comments, so comments in `configuration.yaml` are lost the first time Zigbee2MQTT rewrites it (_inference_ from the writer). "Zigbee2MQTT must be stopped before manually editing `configuration.yaml`, otherwise the changes will get overwritten" ([configuration docs L14](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/configuration/README.md?plain=1#L14)).

### What lives in the coordinator adapter

- "Details about your network are stored in both the coordinator and files under the `data/` directory" ([FAQ L80–L83](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/faq/README.md?plain=1#L80-L83)).
- For Z-Stack (Texas Instruments) adapters, the backup reads these from the adapter's NVRAM: the network information base (PAN ID, extended PAN ID, channel), the active and alternate network keys, the network security material (frame counters), the trust-centre link key seed and table, the APS link-key tables, the address manager table (device addresses), and the adapter's own IEEE address ([`adapter-backup.ts`](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/adapter/z-stack/adapter/adapter-backup.ts)).
- **What's common to all adapters** is the backup model: network options, channel, network key with its sequence number and frame counter, security level, network update ID, coordinator IEEE address, and per device its network address, IEEE address, whether it's a direct child, and its link key ([`backup.ts` L9–L37](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/models/backup.ts#L9-L37)).
- **What the adapter doesn't hold:** what each device is (model, endpoints, clusters) and its friendly name. Those are only in `database.db` and `configuration.yaml` (_inference_ from what each file holds).

### How Zigbee2MQTT starts against the adapter

At every start, zigbee-herdsman compares `configuration.yaml`'s network (PAN ID, extended PAN ID, network key) with the adapter and with `coordinator_backup.json`. What it does next depends on the adapter type. Lars's adapter is unknown until [Survey the Pi and Panel in Lars](https://github.com/jensdenbraber/ProjectLars/issues/84) (item 19).

| Situation | Z-Stack (TI) | Ember (Silicon Labs) | deCONZ (ConBee/RaspBee) |
|---|---|---|---|
| Config matches the adapter | Resumes | Resumes | Resumes |
| Config differs; the backup matches the adapter | **Refuses to start** ("configuration-adapter mismatch") | Leaves the adapter's network, then forms a **new** network from the config | Rewrites the adapter's parameters to the config |
| Config differs; the backup matches the config | Restores the backup onto the adapter, with frame counters raised by 2500 | Leaves, then re-forms from the backup | Rewrites to the config, taking MAC address and frame counter from the backup |
| Config differs; no backup | **Forms a new network** | Leaves, then **forms a new network** | Rewrites to the config: **a new network** (_inference_) |
| Adapter empty (new or erased); the backup matches the config | Restores the backup | Forms from the backup | Writes the config, using backup values |

Sources: Z-Stack [`manager.ts` L110–L279](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/adapter/z-stack/adapter/manager.ts#L110-L279), [`adapter-backup.ts` L296–L299](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/adapter/z-stack/adapter/adapter-backup.ts#L296-L299); Ember [`emberAdapter.ts` L839–L1040](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/adapter/ember/adapter/emberAdapter.ts#L839-L1040); deCONZ [`driver.ts` L373–L560](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/adapter/deconz/driver/driver.ts#L373-L560).

- **When a new network is formed** ("reset"), `database.db` is copied to `database.db.backup` and then cleared ([`controller.ts` L186–L195](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/controller/controller.ts#L186-L195)). Changing the network key or PAN ID "requires re-pairing of all devices" ([FAQ L85–L91](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/faq/README.md?plain=1#L85-L91)).
- **Messages from a device missing from `database.db` are dropped:** herdsman asks the device for its IEEE address, and if that isn't in the database either, logs "Data is from unknown device … skipping" ([`controller.ts` L1012–L1019](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/controller/controller.ts#L1012-L1019)). A device announce from an unknown device is ignored too ([L711–L717](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/controller/controller.ts#L711-L717)). No other code path adds a device except a join, so each Sensor would have to be reset and paired again (_inference_).
- **Default network values are public.** Without `network_key` in the config, Zigbee2MQTT uses the documented default key `[1, 3, 5, …]` and PAN ID `0x1a62` ([`settings.ts` L103–L113](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/settings.ts#L103-L113)). `GENERATE` makes a random key or PAN ID on the next start and writes it back into the config ([`zigbee.ts` L216–L232](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/zigbee.ts#L216-L232); [network docs L26](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/configuration/zigbee-network.md?plain=1#L26)).
- **Coordinator backups:** the docs say only Z-Stack and Ember support them ([adapters docs L41–L43](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/adapters/README.md?plain=1#L41-L43); [FAQ L61](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/faq/README.md?plain=1#L61)). herdsman 11.2.0's deCONZ adapter also reports backup support and reads the backup ([`deconzAdapter.ts` L548–L574](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/adapter/deconz/adapter/deconzAdapter.ts#L548-L574)), so the docs may lag the code (_inference_).

### What to keep so Sensors keep working

| Kept after the reflash | Lost | Result |
|---|---|---|
| The whole data directory | — | **Works as before.** "Switching the system running Zigbee2MQTT … make sure to copy over the contents of the `data` directory" ([FAQ L109–L110](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/faq/README.md?plain=1#L109-L110)) |
| `configuration.yaml` (or its network values) and `database.db` | `coordinator_backup.json`, `state.json`, logs | Works. The backup is written again at the next start; states fill in as Sensors report |
| Network values only | `database.db` | Adapter resumes, but every Sensor is unknown: **pair each again** (_inference_, see above) |
| `database.db` only | Network values (a fresh config with `GENERATE`) | **New network:** database cleared, every Sensor paired again. Z-Stack refuses to start instead if the old `coordinator_backup.json` is present |
| Nothing | — | Onboarding runs, a new network is formed on the adapter, every Sensor paired again |

The friendly names in `devices:` matter for the Dashboard too: they set each Sensor's topic (`zigbee2mqtt/<friendly name>`). Lose them and the topics change to IEEE addresses (_inference_ from the topic docs).

### Restoring on a fresh install

- **Steps from the FAQ:** stop Zigbee2MQTT, put the data directory's contents in place, fix the adapter path in `configuration.yaml` if it changed, start ([FAQ L80–L83](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/faq/README.md?plain=1#L80-L83)). A newer Zigbee2MQTT migrates the old config by itself and keeps a copy ([configuration update docs L7–L9](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/configuration/configuration-update.md?plain=1#L7-L9)). Updating or downgrading doesn't need re-pairing ([FAQ L101–L103](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/faq/README.md?plain=1#L101-L103)).
- **A backup can be taken while it runs:** the MQTT request `zigbee2mqtt/bridge/request/backup` first refreshes `coordinator_backup.json`, then returns a base64 zip of the data directory without `log/` and `ota/` ([MQTT docs L462–L464](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/usage/mqtt_topics_and_messages.md?plain=1#L462-L464); [`bridge.ts` L328–L343](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/extension/bridge.ts#L328-L343)). The WindFront frontend's Tools tab saves that zip as a browser download ([`Tools.tsx` L24–L55](https://github.com/Nerivec/zigbee2mqtt-windfront/blob/eedbc739829fa2eb2e9ce2a167081169c3d8f5f0/src/components/settings-page/tabs/Tools.tsx#L24-L55)). The frontend has to be on for that.
- **There's no restore request or restore button**: none in the MQTT docs or the Tools tab. Restoring means copying files back while Zigbee2MQTT is stopped.
- **First start with no `configuration.yaml`:** Zigbee2MQTT creates the data directory, writes minimal defaults with `network_key`, `pan_id` and `ext_pan_id` set to `GENERATE`, and starts the onboarding web page on port 8080 unless `Z2M_ONBOARD_NO_SERVER=1` ([`onboarding.ts` L261–L316](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/onboarding.ts#L261-L316); [`settings.ts` L157–L184](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/settings.ts#L157-L184); [getting started L31–L58](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/getting-started/README.md?plain=1#L31-L58)). Against Lars's existing adapter, that forms a new network (table above).

### Secrets in Zigbee2MQTT's files

| Value | Where | Notes |
|---|---|---|
| **Network key** (`advanced.network_key`) | `configuration.yaml`, or a file referenced as `'!secret.yaml network_key'` | Anyone with it can read and inject traffic on Lars's Zigbee network (_inference_). herdsman logs it as `"HIDDEN"` ([`controller.ts` L144](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/controller/controller.ts#L144)) |
| **`coordinator_backup.json`** | Data directory | Holds the network key and every device's link key in hex ([`backup-storage-unified.ts`](https://github.com/Koenkk/zigbee-herdsman/blob/v11.2.0/src/models/backup-storage-unified.ts)) |
| `mqtt.user`, `mqtt.password`, `mqtt.server` | `configuration.yaml` or `!` reference | Lars's broker is anonymous ([Accepting pin-mapping changes only from the Panel](https://github.com/jensdenbraber/ProjectLars/issues/98)), so likely unused |
| `frontend.auth_token` | `configuration.yaml` or `!` reference | Only if the frontend is protected |
| TLS keys (`frontend.ssl_key`, `mqtt.key`) | Paths to files | Only if TLS is used |
| PAN ID, extended PAN ID, channel | `configuration.yaml` | Identify the network but aren't keys. They **can't** be `!` references: only the five values above can ([`settings.ts` L241–L259, L335–L367](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/settings.ts#L335-L367)) |

- When Zigbee2MQTT rewrites the config, a referenced value is written back to its own file, not inlined ([`settings.ts` L241–L259](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/settings.ts#L241-L259); [network docs L57–L73](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/configuration/zigbee-network.md?plain=1#L57-L73)).
- **A backup zip contains `configuration.yaml` and `coordinator_backup.json`**, so the zip is as secret as the key (_inference_).
- `database.db` wasn't checked for key material.

### Keeping configuration and state apart (for the `pi/` configuration)

These are the mechanisms Zigbee2MQTT offers. Which to use is for [Mosquitto and Zigbee2MQTT configuration in pi/](https://github.com/jensdenbraber/ProjectLars/issues/143).

- **`ZIGBEE2MQTT_DATA`** puts the whole data directory anywhere, for example on kept storage, while the program stays in the image ([Linux install docs L142–L143](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/installation/01_linux.md?plain=1#L142-L143)).
- **`devices: devices.yaml` and `groups: groups.yaml`** move the parts Zigbee2MQTT adds on pairing into their own files. Zigbee2MQTT then writes those files, not `configuration.yaml` ([`settings.ts` L214–L237](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/settings.ts#L214-L237)).
- **`!secret.yaml network_key`** keeps the key out of `configuration.yaml`.
- **`ZIGBEE2MQTT_CONFIG_*` environment variables** override settings, but Zigbee2MQTT writes them into `configuration.yaml` at every start ([`onboarding.ts` L296–L297](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/onboarding.ts#L296-L297); [`settings.ts` L239](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/lib/util/settings.ts#L239)). The docs say they "are not persisted", which this code contradicts ([configuration update docs L11–L12](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/configuration/configuration-update.md?plain=1#L11-L12)).
- **`configuration.yaml` itself can't be read-only:** Zigbee2MQTT writes it at every start and on changes. Even with `devices:` split out, it still holds `version` and the values that `GENERATE` produced, so it's state too (_inference_).

## (b) Mosquitto

### Persistence

| Setting (2.0.21) | Meaning | Default |
|---|---|---|
| `persistence true/false` | Write "connection, subscription and message data" to `mosquitto.db` and reload it at start. If false, "the data will be stored in memory only" | `false` |
| `persistence_location` | Folder for the file | Current directory |
| `persistence_file` | File name | `mosquitto.db` |
| `autosave_interval` | Seconds between saves. With `0`, saved only on exit or `SIGUSR1` | `1800` (30 min) |
| `autosave_on_changes` | Count changes (subscriptions, retained messages received, queued messages) instead of seconds | `false` |
| `user` | The user Mosquitto drops to; it "must have read/write access to the persistence database" | `mosquitto` |

Sources: [man page 2.0.21, L308–L340, L793–L842, L1067–L1082](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.0.21/man/mosquitto.conf.5.xml#L793-L842).

- **Debian's package turns persistence on:** its `mosquitto.conf` has `persistence true` and `persistence_location /var/lib/mosquitto/` and sets no autosave interval ([Debian `mosquitto.conf`](https://sources.debian.org/src/mosquitto/2.0.21-1/debian/mosquitto.conf/)). The postinst `chown`s only `/var/lib/mosquitto` to the `mosquitto` user ([Debian postinst](https://sources.debian.org/src/mosquitto/2.0.21-1/debian/mosquitto.postinst/)). Debian trixie ships **2.0.21** ([madison](https://qa.debian.org/madison.php?package=mosquitto)).
- **"The persistence file may change its format in a new version"**: newer versions read old files, but save only in the latest format, so a downgrade may not read it ([man page L807–L812](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.0.21/man/mosquitto.conf.5.xml#L807-L812)).
- **Mosquitto 2.1** keeps the built-in persistence but says "it is recommended that a plugin based persistence is used instead" ([man page 2.1.4 L1007–L1040](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.1.4/man/mosquitto.conf.5.xml#L1007-L1040)). 2.1.0 (2026-01-29) added a **persist-sqlite** plugin, and 2.1.2 forbids using both at once ([ChangeLog](https://mosquitto.org/ChangeLog.txt)).
  - The plugin writes `mosquitto.sqlite3` in `persistence_location`, in WAL mode with `synchronous=normal`, and commits every **5 seconds** by default. Options: `flush_period`, `sync` (`off`, `normal`, `full`, `extra`), `page_size`, `db_file` ([`plugin.c` L56–L141](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.1.4/plugins/persist-sqlite/plugin.c#L56-L141), [`init.c` L484–L500](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.1.4/plugins/persist-sqlite/init.c#L484-L500), [`tick.c` L36–L42](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.1.4/plugins/persist-sqlite/tick.c#L36-L42)).
  - It's **not in Debian trixie** (2.0.21). The mosquitto.org repo's trixie package 2.1.4 ships `mosquitto_persist_sqlite.so` ([Contents-arm64](https://repo.mosquitto.org/debian/dists/trixie/main/Contents-arm64.gz)).

### What a power cut does

- **Built-in store:** each save writes the whole database to `mosquitto.db.new`, `fflush`es and `fsync`s it, then renames it over `mosquitto.db` ([`persist_write.c` L320–L445](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.0.21/src/persist_write.c#L320-L445)). So after a power cut the file is the last complete save, and **everything since that save is lost**: up to 30 minutes of retained messages with the default interval. A clean stop (`systemctl stop`, shutdown or reboot) saves first ([man page L793–L805](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.0.21/man/mosquitto.conf.5.xml#L793-L805)).
- **SQLite plugin (2.1):** "WAL mode is always consistent with synchronous=NORMAL", but "a transaction committed in WAL mode with synchronous=NORMAL might roll back following a power loss" ([SQLite PRAGMA synchronous](https://www.sqlite.org/pragma.html#pragma_synchronous)). With the 5-second flush, a power cut loses a few seconds (_inference_).
- **Shortening the built-in interval** (say 60 s) narrows the loss. Each save rewrites the whole file, so it costs more SD-card writes (_inference_).

### History and the other retained messages

- **The Dashboard gets History only as retained MQTT series**, republished every 5 minutes (24 u, states) and 30 minutes (7 dagen) ([ADR 0002](https://github.com/jensdenbraber/ProjectLars/blob/docs/adr-0002-history-retained-mqtt/docs/adr/0002-history-as-retained-mqtt-series.md)).
- **Mosquitto keeps retained messages across its own restart only through persistence**, and across a reflash only if the persistence file sits on kept storage (man page, above).
- **Whether History depends on that is up to Lars's History service**, which is off-map and not designed (_inference_ for both cases):
  - **It keeps its own 7 days** (a file or database of its own): the broker's copy is a cache. After a reflash or a lost `mosquitto.db`, History returns at the next republish, within 5 or 30 minutes, **as long as the service's own store survives**. Then that store, not Mosquitto, is what must be kept.
  - **It keeps nothing but the retained messages** (it reads its own series back at start): `mosquitto.db` is History's only copy. Every reflash without it, and every power cut, loses History (up to 30 minutes with the default interval).
- **Other retained messages**, per publisher:
  - Zigbee2MQTT republishes its `bridge/…` topics at start.
  - Its device messages are retained only for devices set to `retain: true`; the default is `false` ([devices docs L59–L60](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/configuration/devices-groups.md?plain=1#L59-L60)).
  - Whether the Fresh water Sensor or the pin service retain anything is for [Watch live MQTT traffic on Lars's broker](https://github.com/jensdenbraber/ProjectLars/issues/77) and the pin service's contract.
- **Restoring an old `mosquitto.db` brings back old retained messages** until their publishers send new ones (_inference_).

## (c) Where data can live

### On the SD card

**What a reflash with Raspberry Pi Imager does:**

- Imager "warns you that it's about to erase all data on your storage device" ([docs L35](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/imager/write-an-image.adoc?plain=1#L35)). The command line "doesn't ask for confirmation" ([docs L65](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/imager/command-line.adoc?plain=1#L65)).
- In code, Imager **zeroes the first and the last megabyte of the card**, then writes the image from the start ([`downloadthread.cpp` L532–L669](https://github.com/raspberrypi/rpi-imager/blob/v2.0.12/src/downloadthread.cpp#L532-L669)). The first megabyte holds the partition table, so after the write the card has **the image's partition table** (_inference_ from the layout).
- Bytes between the end of the image and the last megabyte aren't written. But a third partition made after an earlier flash is gone from the table, and the next first boot grows the root partition over that space (below). So its data doesn't survive in any usable form (_inference_). Re-creating the partition entry at the same offsets before first boot was not researched and is risky.
- If the image itself contains a third partition, its (empty) contents are written over the old data (_inference_).

**The first-boot resize in the current image:**

- pi-gen builds **two partitions**: a 512 MB FAT `bootfs` and an ext4 `rootfs` labelled `rootfs`, sized to the content plus 20% and 200 MB ([`prerun.sh` L12–L33, L92](https://github.com/RPi-Distro/pi-gen/blob/2026-11-30-raspios-trixie-arm64/export-image/prerun.sh#L12-L33)). There's no setting for more partitions. A custom export folder can replace the script (`EXPORT_CONFIG_DIR`, [README L229–L235](https://github.com/RPi-Distro/pi-gen/blob/2026-11-30-raspios-trixie-arm64/README.md?plain=1#L229-L235)).
- `cmdline.txt` ends in **`resize`** ([`cmdline.txt`](https://github.com/RPi-Distro/pi-gen/blob/2026-11-30-raspios-trixie-arm64/stage1/00-boot-files/files/cmdline.txt)). On the first boot an initramfs script grows **partition 2 to the end of the card** (up to the MBR limit of 2 TiB), only if root is partition 2. Otherwise it logs "Resize skipped due to unexpected partition table" ([`resize_early` L11–L72](https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/15fa44812659b8cfab0b8605ac2b525c1277ff51/initramfs-tools/scripts/local-premount/resize_early#L11-L72)).
- `rpi-resize.service` (first boot only, enabled by pi-gen) pulls in `systemd-growfs-root` to grow the file system ([unit](https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/15fa44812659b8cfab0b8605ac2b525c1277ff51/debian/raspberrypi-sys-mods.rpi-resize.service); [pi-gen L31](https://github.com/RPi-Distro/pi-gen/blob/2026-11-30-raspios-trixie-arm64/stage2/01-sys-tweaks/01-run.sh#L31)).
- On the same first boot, another script gives the card **a new random disk ID**, rewrites it in `fstab` and `cmdline.txt`, and removes `resize` from `cmdline.txt` ([`set_partuuid` L30–L56](https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/15fa44812659b8cfab0b8605ac2b525c1277ff51/initramfs-tools/scripts/local-bottom/set_partuuid#L30-L56)). So PARTUUIDs change with every flash. The `sed` replaces the old ID everywhere in `fstab`, so a `PARTUUID=…-03` line would follow too (_inference_).
- **A third partition after root** would make "grow partition 2 to the card's end" overlap it. What `parted` and the script then do was not tested (_inference_). An image with a data partition would have to drop `resize` and size partitions itself, or create the data partition on first boot before anything grows root.

**When a partition on the card does help:** if updates write only the boot and root partitions instead of the whole card, which is the question of [Updating Lars's Pi: in place or by reflash](https://github.com/jensdenbraber/ProjectLars/issues/138) and its research, [Updating a Raspberry Pi in place, or reflashing it](https://github.com/jensdenbraber/ProjectLars/issues/131). Also as the writable part beside the overlay file system (below).

### The overlay file system and a data partition

- raspi-config's overlay installs Debian's `overlayroot` and adds `overlayroot=tmpfs` to `cmdline.txt` ([`raspi-config` L3427–L3452](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L3427-L3452)). Raspberry Pi doesn't ship its own `overlayroot` (not in its [trixie arm64 index](http://archive.raspberrypi.com/debian/dists/trixie/main/binary-arm64/Packages.gz)).
- `overlayroot`'s `recurse` option defaults to **1: "all filesystems will be mounted read-only"**, including other partitions in `fstab`. With `recurse=0`, "changes to other filesystems will be permanent" ([`overlayroot.conf` L85–L92](https://sources.debian.org/src/cloud-initramfs-tools/0.18.debian14/overlayroot/etc/overlayroot.conf/#L85)).
- So with raspi-config's setting as is, a data partition would be read-only too and lose its writes at reboot. Keeping data writable under the overlay takes `overlayroot=tmpfs:recurse=0` (_inference_ from the option's documented syntax, `overlayroot=tmpfs:PARAMETERS`).

### On a USB stick or SSD

- Imager writes only the device chosen as storage, so a separate stick keeps its data across a reflash of the card (_inference_).
- **Boot order:** the Pi 4's default is "Try SD first, followed by USB-MSD" (`0xf41`), so a data stick doesn't get in the way while a card is in ([bootloader docs L143–L144](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/raspberry-pi/eeprom-bootloader.adoc?plain=1#L143-L144)).
- **Mounting:**
  - Raspberry Pi's docs mount by UUID in `fstab` with `nofail`. "If you do not have the storage device attached when the Raspberry Pi starts, it will take an extra 90 seconds to start up", shortened with `x-systemd.device-timeout=30` ([external storage docs L74–L103](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/configuration/external-storage.adoc?plain=1#L74-L103)).
  - A `LABEL=` entry works the same way and is the same on every stick formatted with that label (_inference_).
  - The desktop also automounts USB drives under `/media/<user>/<label>` (same docs, L5).
- **"With `nofail`, this mount will be only wanted, not required"**, so boot goes on without it ([`systemd.mount`](https://www.freedesktop.org/software/systemd/man/latest/systemd.mount.html)).
  - A service that keeps its data there then starts on an empty folder on the root file system, unless its unit has `RequiresMountsFor=<path>`. That option "automatically adds dependencies of type Requires= and After= for all mount units required to access the specified path" ([`systemd.unit`](https://www.freedesktop.org/software/systemd/man/latest/systemd.unit.html)).
  - For Zigbee2MQTT an empty data folder means onboarding and a new network (section a) (_inference_).
- **Hardware limits:**
  - The Pi 4's USB ports share **1.2 A** in total ([power supply docs L73–L75](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/raspberry-pi/power-supplies.adoc?plain=1#L73-L75)).
  - Zigbee2MQTT's docs warn that USB 3 devices and **SSDs** near the adapter interfere: use a USB extension cable and a USB 2 port ([range docs L20–L28](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/advanced/zigbee/02_improve_network_range_and_stability.md?plain=1#L20-L28)).
  - Adapter crashes "especially occur with external SSD" on a bad supply ([FAQ L169](https://github.com/Koenkk/zigbee2mqtt.io/blob/92ae15effd6c0c0c2ccdfd9ae5f888c411d3de43/docs/guide/faq/README.md?plain=1#L169)).

### Backup and restore by hand

- **Zigbee2MQTT:** the frontend's backup download, or the MQTT backup request, from a laptop or a Phone browser. Restoring is a file copy over SSH while it's stopped (section a). Whether a Phone browser saves the zip was not tested.
- **Mosquitto:** `SIGUSR1` forces a save ([man page L801–L803](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.0.21/man/mosquitto.conf.5.xml#L801-L803)), then `mosquitto.db` is copied off over SSH. It goes back with Mosquitto stopped. There's no backup API.
- **Pin mapping, SSH host keys:** files, so copied over SSH like the rest.
- **Limits:**
  - Anything since the last backup is lost: new pairings, History since then, and friendly-name changes.
  - A Phone can take Zigbee2MQTT's zip but can't put anything back without a receiving service on the Pi, which doesn't exist (_inference_).

### Comparison

| Option | Survives a whole-card reflash | How the image finds it | First boot with no data yet | Costs and risks |
|---|---|---|---|---|
| **Data partition on the SD card** | **No** (Imager rewrites the partition table; the resize grows root over the space) | `LABEL=` or `PARTUUID=…-03` in `fstab` | The image or a first-boot script creates and formats it | Custom export stage or first-boot partitioning; root resize adapted. Pays off only with partition-only updates or the overlay file system (`recurse=0`) |
| **USB stick or SSD** | **Yes** (_inference_) | `LABEL=`/`UUID=` with `nofail`, and `RequiresMountsFor=` on the services | A blank stick needs formatting and the services' folders created. A missing stick must keep the services from starting empty | One more part to lose or knock loose. USB power budget. SSD/USB 3 interference with the Zigbee adapter |
| **Backup to a laptop or Phone, restore after flashing** | **Yes, up to the last backup** | A restore step before the services start | Same as "nowhere" until restored | By hand. Whatever happened since the last backup is lost. Restored retained messages are stale until republished |
| **Nowhere** | No | — | Every boot after a flash is a first boot | Every Sensor paired again; History restarts empty (unless its service keeps it elsewhere); pin mapping chosen again on the Panel; new SSH host key; clock starts at image build time |

## (d) Other small files that are state

### The pin mapping

- Its format and location are open in [The pin service: build or reuse, runtime and storage](https://github.com/jensdenbraber/ProjectLars/issues/100). The SSH fallback from [Accepting pin-mapping changes only from the Panel](https://github.com/jensdenbraber/ProjectLars/issues/98) favours a file a person can edit.
- It's written from the Panel's Settings, so it's state, not configuration. It goes wherever the other kept data goes (_inference_).
- What the pin service does when the mapping is missing at boot belongs to [Keeping Appliances safe when the mapping changes, the Pi boots or the pin service stops](https://github.com/jensdenbraber/ProjectLars/issues/101).

### SSH host keys

- pi-gen deletes all host keys from the image ([`01-run.sh` L55](https://github.com/RPi-Distro/pi-gen/blob/2026-11-30-raspios-trixie-arm64/stage2/01-sys-tweaks/01-run.sh#L55)).
- On first boot `regenerate_ssh_host_keys.service` runs `rm -f /etc/ssh/ssh_host_*_key*` and then `ssh-keygen -A` ([unit L8, L16–L17](https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/15fa44812659b8cfab0b8605ac2b525c1277ff51/debian/raspberrypi-sys-mods.regenerate_ssh_host_keys.service#L8-L17)). cloud-init is told to leave the keys alone ([`99_raspberry-pi.cfg`](https://github.com/RPi-Distro/rpi-cloud-init-mods/blob/05b72290f6f6da9343296bed99d3657ff8a3fb1c/etc/cloud/cloud.cfg.d/99_raspberry-pi.cfg)).
- "First boot" means `/etc/machine-id` says `uninitialized` ([`machine-id(5)`](https://www.freedesktop.org/software/systemd/man/latest/machine-id.html)), which pi-gen writes into every image ([`05-finalise` L57–L59](https://github.com/RPi-Distro/pi-gen/blob/2026-11-30-raspios-trixie-arm64/export-image/05-finalise/01-run.sh#L57-L59)).
- **So every flash gives the Pi new host keys, and keys baked into an image would be deleted** unless that service is turned off.
- **On a laptop that connected before**, ssh "will refuse to connect to hosts whose host key has changed", with the default and with `accept-new` alike ([`ssh_config`](https://man.openbsd.org/ssh_config#StrictHostKeyChecking)). The fix is removing the old entry (`ssh-keygen -R`).
- **To keep keys,** `sshd_config`'s `HostKey` can point at files anywhere, and several are allowed ([`sshd_config`](https://man.openbsd.org/sshd_config#HostKey)). Private host keys are secrets ([Secrets, and Wi-Fi at build time or flash time](https://github.com/jensdenbraber/ProjectLars/issues/137)).

### The Pi's last saved time

- Raspberry Pi OS has `systemd-timesyncd` and no `fake-hwclock` (from [Serving the app and running a kiosk on a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/issues/83)).
- The file `/var/lib/systemd/timesync/clock` is updated on each sync "or after each SaveIntervalSec= time interval". At start, the clock is advanced to the file's modification time if it's behind. systemd also uses that time as its epoch ([`systemd-timesyncd.service(8)`](https://www.freedesktop.org/software/systemd/man/latest/systemd-timesyncd.service.html)).
- `SaveIntervalSec=` "defaults to 60 seconds" (since systemd 250; trixie ships 257) ([`timesyncd.conf(5)`](https://www.freedesktop.org/software/systemd/man/latest/timesyncd.conf.html)).
- **pi-gen creates that file empty while building the image** ([`05-finalise` L19–L20](https://github.com/RPi-Distro/pi-gen/blob/2026-11-30-raspios-trixie-arm64/export-image/05-finalise/01-run.sh#L19-L20)). So a freshly flashed Pi without internet starts at about the image's build time (_inference_: assumes the build keeps the file's date).
- Keeping the file on kept storage would carry the last saved time across a flash (_inference_). How the Pi gets the right time at all is [Keeping the right time on the Pi without internet](https://github.com/jensdenbraber/ProjectLars/issues/90).

### Other files that change on a flash

- **`/etc/machine-id`** is new after every flash (above). NetworkManager's IPv4 DHCP client ID defaults to the MAC address, not the machine ID, so the Pi keeps asking for the same lease ([`ipv4.dhcp-client-id`](https://networkmanager.dev/docs/api/latest/nm-settings-nmcli.html)). Whether its address is fixed is item 7 of the survey. The Fresh water Sensor has the broker's IP hard-coded (map notes).
- **Wi-Fi connection profiles** come from the image or flash-time customisation, not from data: [Secrets, and Wi-Fi at build time or flash time](https://github.com/jensdenbraber/ProjectLars/issues/137).
- **Dashboard builds** copied onto the Pi after the flash: [Updating Lars's Pi: in place or by reflash](https://github.com/jensdenbraber/ProjectLars/issues/138).

## Open gaps

- **Lars's Zigbee adapter: make, chip and adapter type** (`zstack`, `ember` or `deconz`). That decides what happens on a config mismatch and whether `coordinator_backup.json` exists. Survey item 19.
- **Today's Zigbee2MQTT on Lars's Pi:** version, install method, data directory, and whether `configuration.yaml` holds a generated key or the public default. If the default key or PAN ID is in use, keeping them is simple but the network is less private. Survey item 19.
- **Today's Mosquitto persistence** and the size of `mosquitto.db`: survey item 21.
- **How Lars's History service stores History** decides whether `mosquitto.db` is History's only copy. Off-map ([Data needs the spec places on Lars](https://github.com/jensdenbraber/ProjectLars/issues/76)).
- **Not tested:**
  - What the first-boot resize does with a third partition after root.
  - Whether a data partition outside the image survives Imager in a usable form.
  - A Phone browser saving Zigbee2MQTT's backup zip.
  - Zigbee2MQTT's start against a real adapter after each of the losses in the tables.
- **Whether `database.db` holds any key material** was not checked.
- **Docs and code disagree in two places:** `ZIGBEE2MQTT_CONFIG_*` values are written into `configuration.yaml`, and deCONZ reports coordinator-backup support in herdsman 11.2.0. Behaviour may differ in other versions.
- **Moving today's pairings to the first image** (the map's fog) needs a copy of today's data directory before the first flash. Which adapter path the new image uses (`/dev/serial/by-id/…`) must match.
