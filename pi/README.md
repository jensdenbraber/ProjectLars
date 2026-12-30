# pi/

The Pi's image and what goes into it. The decisions are in [ADR 0007](../docs/adr/0007-image-built-on-laptop-with-secrets-inside.md) and [ADR 0008](../docs/adr/0008-files-pushed-packages-by-reflash.md).

```
pi/
├── image/        the pi-gen recipe: changes only with a reflash
│   ├── config    pi-gen tag, stages, hostname, time zone, login settings
│   ├── lars.pub  Lars's SSH public key (committed; see below)
│   └── stage-lars/
├── files/        pushed: one folder per Pi program
├── assemble.sh   one commit's files into a release folder
├── build.sh      assemble, then build the image with pi-gen
├── push.sh       put one commit live on the running Pi, or roll back
└── push-remote.sh  push.sh's half, which runs on the Pi
```

So far the image is Raspberry Pi OS Lite with the login `pi`, Lars's fixed SSH host key, Mosquitto, Zigbee2MQTT, Lars's Wi-Fi (`secrets.env`, a root-only NetworkManager connection), a persistent journal capped at 100 MB, the hardware watchdog (15 s), zram and no swap on the card, GPIO4 held low at boot (`gpio=4=ip,pd`), and one release folder: `/opt/lars/releases/<commit>/`, with `/opt/lars/current` linking to it.

## Building an image

Once, to set up: a WSL 2 Debian trixie distro with `git`, Docker Desktop's WSL integration turned on for it, and the clone that builds inside WSL. Also once: make Lars's login key with `ssh-keygen -t ed25519 -f ~/.ssh/lars_ed25519`, commit the public half as `pi/image/lars.pub`, and back up the private half in the password manager.

1. Close memory-heavy apps, Firefox first. Windows can grow its page file until C: is almost full.
2. Copy `secrets.example.env` to `secrets.env` at the repo root and fill it in from the password manager. Put the SSH host key pair beside it as `ssh_host_ed25519_key` and `ssh_host_ed25519_key.pub`. Both are git-ignored.
3. Pick a commit, for Lars a tagged `dev` commit. Only committed files go in.
4. In WSL, run `pi/build.sh <commit>`. It stops on CRLF line endings or a `REPLACE_ME` in `secrets.env`. It clones pi-gen at the pinned tag into `~/lars-pi-gen` (`LARS_BUILD_DIR`), never the trial's `~/pi-gen`.
5. The image is `lars-<describe>.img.xz` with its `.info`, in `~/lars-images` (`LARS_IMAGE_DIR`). Keep it outside the repo and outside synced folders such as OneDrive, and keep the previous image beside it.
6. Flash it onto the spare card with any imager. Nothing is entered at flash time.

`pi/build.sh --test` builds from `secrets.example.env`, as CI's `pi.yml` does, and names the image `lars-test-<describe>`. It still needs a host key pair beside `secrets.example.env`, and makes a throwaway login key if `lars.pub` isn't committed yet. Never flash a test image onto Lars's Pi.

To resume after a stop, start over: `build.sh` clones pi-gen afresh, because resuming with `CONTINUE=1` reuses a half-installed root and fails with "dpkg was interrupted".

## Checking an image

On the Pi, over Ethernet:

```
ssh pi@lars.local                         # Lars's key; a password is refused
cat /etc/lars-image /opt/lars/current/RELEASE
```

Both show the commit's `git describe`. After flashing the card again, SSH shows the same host key.

The system settings: `journalctl --disk-usage` (persistent, under 100 MB), `systemctl show -p RuntimeWatchdogUSec` (15 s), `swapon` (zram only) and `ls /var/swap` (absent: no writeback file on the card), `findmnt -no OPTIONS /` (has `noatime`), `pinctrl get 4` (input, pulled down) and `sudo ls -l /etc/NetworkManager/system-connections/` (`lars-wifi.nmconnection`, mode 0600, root).

## Mosquitto

`files/mosquitto/mosquitto.conf` is the whole broker config, linked over Debian's. Four anonymous listeners: 1883 (MQTT, all addresses) and 9001 (WebSockets, `127.0.0.1`, for nginx and Phones) follow the network ACL, `files/mosquitto/acl`. A Wi-Fi client reads everything and writes only the two Commands and the Fresh water Sensor's two topics. 1884 (MQTT) and 9002 (WebSockets, for the Panel) are bound to `127.0.0.1` and have no ACL. The pin service, `lars-backlight`, Zigbee2MQTT and `mosquitto_pub` over SSH use 1884. Logs go to journald.

The image gives the release folder's ACL file to `mosquitto`, mode 600, as Mosquitto 2.0.21 wants. `protocol/` holds the grants to the contract's network-writable messages, and `protocol.yml` runs the real config on Debian's Mosquitto and publishes every message on every listener.

## Zigbee2MQTT

Installed natively by `stage-lars/20-zigbee2mqtt` into `/opt/zigbee2mqtt`: Node.js 24 LTS (`node/`, the nodejs.org arm64 tarball) and Zigbee2MQTT from a pinned git tag, built with its own lockfile (`app/`). `stage-lars/20-zigbee2mqtt/versions` holds both pins and their SHA-256 checksums. The build checks both, and a wrong one stops it. Bump them by hand, and only a reflash changes them. The stage also makes the user `zigbee2mqtt`, in `dialout`, and enables `lars-zigbee2mqtt.service`.

The unit (`files/zigbee2mqtt/lars-zigbee2mqtt.service`) runs as `zigbee2mqtt` with `Type=notify`, a 10 s watchdog and `Restart=always`, and keeps its data in `/var/lib/zigbee2mqtt`. It connects to Mosquitto on 1884, so its topics aren't network-writable.

Settings and state are kept apart:

- `files/zigbee2mqtt/configuration.yaml` is pushed and holds every setting except the network key and the two PAN IDs. Its adapter path, type and channel are placeholders until the visit.
- Those three values sit in `/etc/lars/zigbee2mqtt-network.env`, which only root can read. `build.sh` writes it from `secrets.env` (`ZIGBEE_NETWORK_KEY`, `ZIGBEE_PAN_ID`, `ZIGBEE_EXT_PAN_ID`), and a push never touches it.
- At every start, the unit's `ExecStartPre` (`files/zigbee2mqtt/prestart.sh`, as root) writes `/var/lib/zigbee2mqtt/configuration.yaml` from the two. **It refuses to start Zigbee2MQTT** if a value is missing, `GENERATE`, `REPLACE_ME` or Zigbee2MQTT's documented default, and the journal says which: `journalctl -u lars-zigbee2mqtt`. So it can never form a new network on the adapter. The unit retries every 10 s.

A setting changed in the frontend lasts until the next restart: change settings in `pi/`. Pairings and renames land in `devices.yaml` and `groups.yaml`, which are data, kept with `database.db`, `state.json` and `coordinator_backup.json` (`files/zigbee2mqtt/keep`).

The frontend listens on `127.0.0.1:8080` with no token: `ssh -L 8080:localhost:8080 pi@lars.local`, then open `http://localhost:8080`. `protocol/`'s checks hold the base topic to the contract, and run the guard against placeholder, default and valid values.

## Pushing, and rolling back

For a change to a file in the repo, without a reflash. Once, to set up: `rsync` in the WSL distro (`sudo apt install rsync`), and Lars's key at `~/.ssh/lars_ed25519`.

1. Commit the change. Any commit may be pushed, tagged or not.
2. On Lars's Wi-Fi (at home, the spare Pi), in WSL, run `pi/push.sh <commit>`. It:
   1. copies every program's `keep` files from the Pi, with the programs running, to `~/lars-data-copies/<date>-<describe>/` (`LARS_DATA_COPIES`). The copies hold Zigbee2MQTT's network key: they stay outside git, and are kept and pruned by hand. A second push on a day never overwrites the first copy. With no `keep` file yet, the folder is simply empty;
   2. assembles the commit with `assemble.sh` and copies it to `/opt/lars/releases/<commit>/`;
   3. swaps `/opt/lars/current` atomically, creates the links, reloads systemd and restarts the units named by the `restart` file of each `files/` folder that changed.
3. Check with `ssh pi@lars.local cat /etc/lars-image /opt/lars/current/RELEASE`. The Panel shows a new Dashboard at once; Phones get it at their next page load.

A push that fails before the swap leaves the previous release live. `LARS_HOST` (default `lars.local`), `LARS_USER` (`pi`) and `LARS_KEY` change where it connects.

**Rollback:** `pi/push.sh --rollback` swaps `/opt/lars/current` back to the release that was live before (`/opt/lars/previous`), which stays on the Pi, and restarts what changed. Running it again swaps forward.

Secrets and files the Pi writes itself are never pushed, and `push.sh` doesn't set the clock.

## What a Pi program needs

- A numbered `image/stage-lars/<NN>-<program>/` folder that installs its packages, creates its no-login user and enables its `lars-*.service` units.
- A `files/<program>/` folder with:
  - `links`: one line per fixed path on the Pi, `<path on the Pi> <file in this folder>`. The image creates each as a symlink into `/opt/lars/current/files/<program>/`.
  - `restart`: the units to restart when this folder changes.
  - `keep`, if the program keeps data: its paths under `/var/lib/` one per line, to carry at a card swap and to copy before each push.
- A line in `assemble.sh`, if it has code of its own.

## CI

`pi.yml` runs `build.sh --test` on the arm64 runner when `pi/**` or `secrets.example.env` change. The image is thrown away. It has no schedule.
