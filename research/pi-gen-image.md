# Building a Raspberry Pi OS image with pi-gen

Research for [Building a Raspberry Pi OS image with pi-gen](https://github.com/jensdenbraber/ProjectLars/issues/130), on the map [One repo and a Pi image for Lars's software](https://github.com/jensdenbraber/ProjectLars/issues/129). It maps the options for [Where the Pi's image gets built](https://github.com/jensdenbraber/ProjectLars/issues/136), [Secrets, and Wi-Fi at build time or flash time](https://github.com/jensdenbraber/ProjectLars/issues/137), [Updating Lars's Pi: in place or by reflash](https://github.com/jensdenbraber/ProjectLars/issues/138) and [What goes into the Pi's image, and how pi/ is laid out](https://github.com/jensdenbraber/ProjectLars/issues/142). **It decides nothing.**

**Checked:** 2026-11-30. Versions, dates and line numbers are as of that day. Code links point at fixed commits.

**Method:**

- Read pi-gen's source and README on the `arm64` branch, and its tags.
- Read the source of Raspberry Pi Imager, `usimd/pi-gen-action`, and the Raspberry Pi packages that run at first boot (`userconf-pi`, `raspberrypi-sys-mods`, `rpi-cloud-init-mods`, `raspi-config`).
- Read Raspberry Pi's release notes, Imager OS list and apt archive index; Debian, NodeSource, Node.js, npm and Zigbee2MQTT package data; GitHub's docs.
- **Measured nothing myself except two downloads:** an unauthenticated download of a public repo's workflow artifact and of a public Release asset. **Build times come from pi-gen-action's own public CI runs**, read through the GitHub API.
- **Nothing was run on the Pi in Lars**, and no image was built. Anything not read in a source is marked _inference_.

**Sources (shorthand used below):**

| Shorthand | Source |
|---|---|
| **PG** | pi-gen, branch `arm64` @ [`ac7da68`](https://github.com/RPi-Distro/pi-gen/tree/ac7da68984dee90bee0e581a3dd2af067ec824bd) (2026-11-30) |
| **PGA** | `usimd/pi-gen-action` `main` @ [`57519ed`](https://github.com/usimd/pi-gen-action/tree/57519ed0524b88eae38a16b3f2834b47abc14ac3) (2026-11-28; latest release [v2.0.0](https://github.com/usimd/pi-gen-action/releases/tag/v2.0.0), 2026-11-17) |
| **IM** | Raspberry Pi Imager `main` @ [`3f3cf66`](https://github.com/raspberrypi/rpi-imager/tree/3f3cf661e54f5be4e398c0506b6619864b183cf9) (2026-11-25; after release [v2.0.12](https://github.com/raspberrypi/rpi-imager/releases/tag/v2.0.12)) |
| **IMD** | [Raspberry Pi Imager documentation](https://www.raspberrypi.com/documentation/computers/imager.html) |
| **UC** | `userconf-pi` @ [`2dec036`](https://github.com/RPi-Distro/userconf-pi/tree/2dec0368f79b084d9def4e4cfb0cf0720d3ff30c) |
| **SM** | `raspberrypi-sys-mods` @ [`15fa448`](https://github.com/RPi-Distro/raspberrypi-sys-mods/tree/15fa44812659b8cfab0b8605ac2b525c1277ff51) |
| **CIM** | `rpi-cloud-init-mods` @ [`05b7229`](https://github.com/RPi-Distro/rpi-cloud-init-mods/tree/05b72290f6f6da9343296bed99d3657ff8a3fb1c) |
| **RC** | `raspi-config` branch `trixie` @ [`22cea75`](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config) |
| **RN** | [Raspberry Pi OS release notes](https://downloads.raspberrypi.com/raspios_arm64/release_notes.txt), arm64, latest entry 2026-11-30 |
| **OSL** | [Imager OS list](https://downloads.raspberrypi.com/os_list_imagingutility_v4.json), fetched 2026-11-30 |
| **RPA** | [Raspberry Pi apt archive index, trixie arm64](http://archive.raspberrypi.com/debian/dists/trixie/main/binary-arm64/Packages.gz), fetched 2026-11-30 |
| **CINIT** | [Cloud-init on Raspberry Pi OS](https://www.raspberrypi.com/news/cloud-init-on-raspberry-pi-os/) (Raspberry Pi news, 27 November 2025) |

Earlier research this builds on: [research/pi-serving-and-kiosk.md](https://github.com/jensdenbraber/ProjectLars/blob/research/pi-serving-and-kiosk/research/pi-serving-and-kiosk.md) (kiosk, labwc, web servers) and [research/software-updates-in-place.md](https://github.com/jensdenbraber/ProjectLars/blob/research/software-updates-in-place/research/software-updates-in-place.md) (GitHub Release digests, update routes).

---

## Answer in brief

- **Base.** pi-gen's `arm64` branch builds the current 64-bit Raspberry Pi OS: Debian 13 "trixie". Each published image has a matching tag, such as `2026-11-30-raspios-trixie-arm64`. `bookworm-arm64` builds the "Legacy" Bookworm image.
- **Stages.** Stages 0–2 make Lite. Stage 3 adds the Raspberry Pi desktop core (labwc and X11 sessions, lightdm). Stage 4 adds the normal desktop apps. Stage 5 makes Full.
  - **Since the 2026-11-30 release, no stage installs Chromium or Firefox.** A kiosk image has to install a browser itself.
- **Size.** The official 2026-11-30 64-bit images are 545 MB `.img.xz` / 3.1 GB raw (Lite) and 1.18 GB / 5.8 GB (desktop). An image with Lars's software was not built, so its size is unknown.
- **Your own stage** is a folder of numbered steps:
  - package lists;
  - shell scripts run on the build host, with the image's root at `${ROOTFS_DIR}`;
  - scripts run inside the image (chroot);
  - debconf answers and quilt patches.
  - `STAGE_LIST` can point at a stage folder outside pi-gen, so `pi/` could hold Lars's stages while pi-gen stays upstream.
  - Anything works that a script can do: apt packages, files, `systemctl enable`, users, `config.txt` edits, downloads.
  - **Zigbee2MQTT needs a newer Node.js than Debian trixie's 20.19.2.** Its 2.14.3 release declares `^22.2.0 || ^24 || <=26.2`, while its docs say 20 or higher. NodeSource and nodejs.org both publish arm64 builds of 22 and 24.
- **First boot.**
  - pi-gen bakes in the hostname, the first user's name, optional password and SSH key, SSH on or off, the Wi-Fi country, locale and time zone.
  - **pi-gen no longer has a setting for a Wi-Fi network** (removed in 2023).
  - **The SSH host keys are deleted at build time and made fresh on every first boot.**
  - By default the first user must be renamed by a wizard on first boot, unless `DISABLE_FIRST_BOOT_USER_RENAME=1` with a password set at build time.
- **Flash-time settings.**
  - pi-gen images include cloud-init by default, the same mechanism the official Trixie images use.
  - **Raspberry Pi Imager 2.x will not customise an image picked with "Use custom".** It customises a custom image only through a manifest (a JSON file, local or by URL) that declares `"init_format": "cloudinit-rpi"`, or through its command line.
  - Hand-editing `user-data` and `network-config` on the card's FAT boot partition after flashing also works.
  - **So secrets can go in at flash time instead of build time.**
- **Building.**
  - pi-gen runs on Debian, or anywhere with Docker (`build-docker.sh`, a privileged container).
  - On x86 it emulates arm64 with qemu, which pi-gen's README calls "not supported".
  - **On GitHub Actions:** pi-gen-action's own CI builds a Lite-sized image in about **5 minutes of pi-gen time on a free arm64 runner** (8-minute job). **On x64 with qemu it took 24–63 minutes** (29–71-minute jobs).
  - **Cost:** standard runners, arm64 included, are free for public repos. Each job may run up to 6 hours.
  - **On Windows:** WSL2 works if the work folder is not on the NTFS drive (`/mnt/c`), and needs tens of GB.
- **Publishing.**
  - **Release assets:** each file must be under 2 GiB, with no total-size or bandwidth limit, and they download without signing in.
  - **Workflow artifacts:** expire after at most 90 days, and an unauthenticated download got HTTP 401.
  - pi-gen can deploy `.img.xz` directly.
  - Imager writes `.img`, `.zip`, `.gz`, `.xz` and `.zst` from a file. It writes from a URL through a manifest or its command line, and follows GitHub's redirects.
- **Reproducibility.**
  - pi-gen can be pinned to a tag or commit.
  - **The packages cannot be pinned by pi-gen.** It bootstraps from the live Debian mirror and runs `apt-get dist-upgrade` again while exporting.
  - Debian has a snapshot service. The Raspberry Pi archive index lists one version of each package checked (the newest), though old `.deb` files stay in its pool. No snapshot service was found for it.
  - The image records pi-gen's git hash in `/etc/rpi-issue`. A `.info` file next to each image lists every package version.

---

## 1. Base: branch, stages and size

### Which pi-gen matches the current Raspberry Pi OS

| Fact | Source |
|---|---|
| "32 bit images should be built from the `master` branch. 64 bit images should be built from the `arm64` branch." | PG [README L9–L10](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L9-L10) |
| The `arm64` branch hard-codes `ARCH=arm64` and defaults `RELEASE` to `trixie`. Stage 0 warns if `RELEASE` isn't `trixie` | PG [`build.sh` L183–L185](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L183-L185), [`stage0/prerun.sh` L3–L6](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage0/prerun.sh#L3-L6) |
| Other branches: `bookworm`, `bookworm-arm64`, `bullseye`, `bullseye-arm64`, `buster`, `jessie` | `git ls-remote --heads` of [RPi-Distro/pi-gen](https://github.com/RPi-Distro/pi-gen/branches) |
| Every published image has a tag, for example [`2026-11-30-raspios-trixie-arm64`](https://github.com/RPi-Distro/pi-gen/tree/2026-11-30-raspios-trixie-arm64) (`af8df1c`, on `arm64`) and `2026-11-30-raspios-bookworm-arm64` (on `bookworm-arm64`). There are no GitHub Releases, only tags | [pi-gen tags](https://github.com/RPi-Distro/pi-gen/tags); `gh release list` returned none |
| The current release is **2026-11-30** (Debian trixie). A "Legacy" Bookworm release has the same date. Current trixie images use `init_format` `cloudinit-rpi`, Bookworm ones `systemd` | OSL; RN |
| Raspberry Pi: "we do not recommend or support attempting to upgrade a running Bookworm image." "The recommended method is to flash a clean copy of the Trixie image." | [Trixie launch post](https://www.raspberrypi.com/news/trixie-the-new-version-of-raspberry-pi-os/) (2 October 2025) |

### Stages

| Stage | What it adds (arm64 branch) | Exports an image? | Source |
|---|---|---|---|
| 0 | `debootstrap` of Debian trixie from `deb.debian.org`, apt sources (Debian + `archive.raspberrypi.com`), locales, kernel and firmware. Doesn't boot | No | PG [`stage0/prerun.sh` L8–L10](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage0/prerun.sh#L8-L10), [`stage0/02-firmware/01-packages`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage0/02-firmware/01-packages) |
| 1 | `fstab`, `config.txt`, `cmdline.txt`, the first user, hostname, `raspi-config`, `systemd-timesyncd` | No | PG [`stage1/`](https://github.com/RPi-Distro/pi-gen/tree/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage1) |
| 2 | Lite: SSH, sudo, gpio tools, Python, `curl`, `unzip`, NetworkManager, Wi-Fi firmware, Bluetooth, `rpi-connect-lite`, `build-essential`, cloud-init (if enabled) | **Yes, `-lite`** | PG [`stage2/01-sys-tweaks/00-packages`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/01-sys-tweaks/00-packages), [`stage2/EXPORT_IMAGE`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/EXPORT_IMAGE) |
| 3 | `rpd-wayland-core` and `rpd-x-core` (no recommends), `rpd-preferences`, `rpd-theme`; adds the first user to `lpadmin` | No | PG [`stage3/00-install-packages`](https://github.com/RPi-Distro/pi-gen/tree/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage3/00-install-packages) |
| 4 | `rpd-applications`, `rpd-developer`, `rpd-graphics`, `rpd-utilities`, `rpd-wayland-extras`, `rpd-x-extras`; VNC off | **Yes, no suffix** (the "Raspberry Pi OS" desktop image) | PG [`stage4/00-install-packages/00-packages`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage4/00-install-packages/00-packages) |
| 5 | `rpd-recommended-software`, LibreOffice | **Yes, `-full`** | PG [`stage5/`](https://github.com/RPi-Distro/pi-gen/tree/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage5) |

What the desktop metapackages pull in (RPA, `rpd-*` version 1.42):

| Metapackage (stage) | Relevant contents |
|---|---|
| `rpd-wayland-core` (3) | **Depends:** `labwc`, `wf-panel-pi`, `kanshi`, `swayidle`, `wlopm`, `autotouch`, `wlr-randr`, `xwayland`, `rpd-common`, … |
| `rpd-common` (3, via the above) | **Depends:** `lightdm`, `pi-greeter`, `lxsession`, `pcmanfm-pi`, `network-manager`, `pipewire`, `gnome-keyring`, … |
| `rpd-wayland-extras` (4) | **Recommends:** `wayvnc`, `grim`, `squeekboard` (the on-screen keyboard) |
| `rpd-utilities` (4) | **Recommends:** `piwiz` (the first-boot wizard), `rpi-connect`, `rpi-imager`, … |
| `rpd-applications` (4) | **Recommends:** `browser-choice`, `rpi-chromium-mods`, `rpi-firefox-mods`, `vlc`, `thonny`, `geany` |
| `rpd-recommended-software` (5) | **Recommends:** `chromium`, `firefox`, `libreoffice-pi`, … |

- **No browser by default any more.** The 2026-11-30 release notes: "Chromium and Firefox browsers no longer installed by default" and "New browser-choice application runs when a browser shortcut is accessed, offering a choice of browsers to install" (RN). In the stages above, only stage 5 still lists `chromium` (as a Recommends).
- `chromium` is `1:156.0.8078.114-1~deb13u1+rpt1` in the Raspberry Pi archive, Installed-Size 300,337 KiB, and recommends `rpi-chromium-mods` (RPA).
- Stage 2's README note: Lite "contains a number of tools for development, including `Python`, `Lua` and the `build-essential` package. If you are creating an image to deploy in products, be sure to remove extraneous development tools" (PG [README L373–L376](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L373-L376)).

**Ways to get a Panel kiosk, as stage choices** (options, not compared on the Panel; the kiosk itself is chosen in [Running the Dashboard on the Panel](https://github.com/jensdenbraber/ProjectLars/issues/89)):

| Stages | What you get | What you add yourself |
|---|---|---|
| 0–2 + own | Lite, no desktop | A compositor or session (labwc from the Raspberry Pi archive, or `cage` from Debian), a login or autostart, the browser |
| 0–3 + own | Raspberry Pi's labwc session, lightdm, `autotouch`, `swayidle`/`wlopm`; no apps, no `piwiz`, no `squeekboard` | The browser, autologin, kiosk autostart. _Inference:_ with the default first-boot rename, `rename-user` writes a `piwiz` autostart entry, but `piwiz` comes from stage 4, so the rename would need another route (see [section 3](#3-first-boot-settings)) |
| 0–4 + own | The standard desktop image | The browser (since 2026-11-30), autologin, kiosk autostart; removing apps if wanted |

- Desktop autologin from a script: `raspi-config nonint do_boot_behaviour B4` sets `graphical.target` and writes `autologin-user=$USER` to `/etc/lightdm/lightdm.conf` (RC [L1990–L2040](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L1990-L2040)). pi-gen calls `raspi-config nonint` the same way in its own stages, with `SUDO_USER` set (PG [`stage4/01-disable-wayvnc/00-run.sh`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage4/01-disable-wayvnc/00-run.sh)).

### Image size

| Official image (OSL) | Release | `.img.xz` download | Raw image |
|---|---|---|---|
| Raspberry Pi OS Lite (64-bit) | 2026-11-30 | 544,720,048 B (~545 MB) | 3,103,784,960 B (~3.1 GB) |
| Raspberry Pi OS (64-bit), desktop, no browser | 2026-11-30 | 1,181,933,160 B (~1.18 GB) | 5,813,305,344 B (~5.8 GB) |
| Raspberry Pi OS Full (64-bit) | 2026-10-06 | 2,064,882,780 B (~2.06 GB) | 9,965,666,304 B (~10 GB) |
| Legacy (Bookworm) Lite / desktop (64-bit) | 2026-11-30 | 446 MB / 1.23 GB | 2.7 GB / 6.3 GB |

- pi-gen sizes the image from the content: a 512 MiB FAT boot partition, plus an ext4 root partition of the root file system's size **+ 20 % + 200 MiB**, aligned to 8 MiB (PG [`export-image/prerun.sh` L12–L27](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/prerun.sh#L12-L27)).
- The root partition grows to fill the card on first boot (`resize` in `cmdline.txt`, `rpi-resize.service`) (PG [`stage1/00-boot-files/files/cmdline.txt`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage1/00-boot-files/files/cmdline.txt); SM [`rpi-resize.service`](https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/15fa44812659b8cfab0b8605ac2b525c1277ff51/debian/raspberrypi-sys-mods.rpi-resize.service)).
- _Inference:_ an image with stage 3 or 4, Chromium (~293 MiB installed), Node.js, Zigbee2MQTT, Mosquitto and a web server would land between the Lite and desktop sizes above, plus Chromium. Not measured.

---

## 2. Your own stage

### How a stage works

| Fact | Source |
|---|---|
| `build.sh` runs each stage folder in order, skipping one that holds a `SKIP` file. It runs `prerun.sh`, then each sub-folder, then each numbered file in it | PG [README L255–L295](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L255-L295), [`build.sh` L85–L126](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L85-L126) |
| Per number `NN` (00–99), in this order: `NN-debconf` (fed to `debconf-set-selections`), `NN-packages-nr` (`apt-get install --no-install-recommends`), `NN-packages` (`apt-get install`), `NN-patches/` (quilt), `NN-run.sh` (on the build host, must be executable), `NN-run-chroot.sh` (inside the image) | PG [`build.sh` L4–L82](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L4-L82) |
| A stage normally starts with a `prerun.sh` that calls `copy_previous` (rsync of the previous stage's root file system) | e.g. PG [`stage4/prerun.sh`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage4/prerun.sh); PG [`scripts/common` L34–L42](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/scripts/common#L34-L42) |
| An `EXPORT_IMAGE` file in a stage makes an image from it. `SKIP_IMAGES` suppresses that | PG [README L292–L295, L393–L405](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L393-L405) |
| `STAGE_LIST`: "setting to `"stage0 stage1 mystage stage2"` will run the contents of `mystage` before stage2 … An absolute or relative path can be given for stages outside the pi-gen directory." `EXPORT_CONFIG_DIR` does the same for the export scripts | PG [README L229–L235](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L229-L235) |
| `on_chroot` mounts `/proc`, `/dev`, `/sys`, a tmpfs `/run` and `/tmp`, then runs the script in the image with `capsh --chroot` | PG [`scripts/common` L82–L108](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/scripts/common#L82-L108) |
| `config` is a sourced bash file. `-c file` adds a second one, read after `config` | PG [README L55–L61, L247–L253](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L247-L253) |
| `APT_PROXY` (not kept in the image) and `TEMP_REPO` (an extra apt source only during the build) | PG [README L82–L93](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L82-L93); [`export-image/02-set-sources/01-run.sh` L3–L4](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/02-set-sources/01-run.sh#L3-L4) |
| A working custom stage outside pi-gen: pi-gen-action's test stage has `prerun.sh` (`copy_previous`), an empty `EXPORT_IMAGE`, and `00-nodejs/` with `01-packages` (`curl`, `nodejs`) and `00-run-chroot.sh` | PGA [`__test__/it-test-stage`](https://github.com/usimd/pi-gen-action/tree/57519ed0524b88eae38a16b3f2834b47abc14ac3/__test__/it-test-stage) |

### The pieces the ticket asks about

| Need | How, with pi-gen's own mechanisms | Source |
|---|---|---|
| **apt packages** | `NN-packages` / `NN-packages-nr`, one or more per line. Anything in Debian trixie or the Raspberry Pi archive. Mosquitto, Caddy, nginx and lighttpd are all in Debian ([earlier research](https://github.com/jensdenbraber/ProjectLars/blob/research/pi-serving-and-kiosk/research/pi-serving-and-kiosk.md#comparison)) | PG [README L281–L285](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L281-L285) |
| **Files** | `NN-run.sh` with `install -m … files/x "${ROOTFS_DIR}/…"`, as pi-gen does for `fstab` and `config.txt` | PG [`stage1/00-boot-files/00-run.sh`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage1/00-boot-files/00-run.sh), [`stage1/01-sys-tweaks/00-run.sh` L3](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage1/01-sys-tweaks/00-run.sh#L3) |
| **systemd units** | Install the unit file, then `systemctl enable …` inside `on_chroot`, as pi-gen does for `ssh` and `rpi-resize` | PG [`stage2/01-sys-tweaks/01-run.sh` L15–L31](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/01-sys-tweaks/01-run.sh#L15-L31) |
| **Users and groups** | `groupadd` / `adduser` inside `on_chroot`. pi-gen adds the first user to `adm dialout cdrom audio users sudo video games plugdev input gpio spi i2c netdev render` | PG [`stage2/01-sys-tweaks/01-run.sh` L30–L39](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/01-sys-tweaks/01-run.sh#L30-L39) |
| **`config.txt`** | The file lives at `${ROOTFS_DIR}/boot/firmware/config.txt`; `/boot/config.txt` only says "DO NOT EDIT THIS FILE". The default has `dtoverlay=vc4-kms-v3d`, `display_auto_detect=1`, `camera_auto_detect=1`, `arm_64bit=1`. A stage can append or `sed` it | PG [`stage1/00-boot-files/00-run.sh` L9–L14](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage1/00-boot-files/00-run.sh#L9-L14), [`files/config.txt`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage1/00-boot-files/files/config.txt) |
| **Downloads during the build** | `NN-run.sh` runs on the build host and can `curl`; `on_chroot` scripts also have network (apt uses it). pi-gen's Docker image has `curl`, `zip` and `xz` but **not `unzip`**; the Lite root file system has `unzip` | PG [`Dockerfile` L6–L12](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/Dockerfile#L6-L12), [`stage2/01-sys-tweaks/00-packages`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/01-sys-tweaks/00-packages) |
| **Desktop autologin** | `raspi-config nonint do_boot_behaviour B4` with `SUDO_USER` set | RC [L1990–L2040](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L1990-L2040) |

### Software that isn't in Debian

**Zigbee2MQTT and Node.js:**

| Fact | Source |
|---|---|
| Zigbee2MQTT's Linux guide: `node --version` should show "v20.x.x or higher". It installs Node.js from NodeSource (`setup_lts.x`), then `git clone --depth 1 https://github.com/Koenkk/zigbee2mqtt.git /opt/zigbee2mqtt` and `pnpm install --frozen-lockfile` (pnpm via `corepack enable`). Update: `./update.sh` | [Zigbee2MQTT: Linux installation](https://www.zigbee2mqtt.io/guide/installation/01_linux.html) |
| Its suggested unit: `Type=notify`, `User=pi`, `WorkingDirectory=/opt/zigbee2mqtt`, `ExecStart=/usr/bin/node index.js`, `Restart=always`, `RestartSec=10s`. `ZIGBEE2MQTT_DATA` moves the data folder | same page |
| **Zigbee2MQTT 2.14.3** (latest, 2026-11-01) declares `"engines": {"node": "^22.2.0 \|\| ^24 \|\| <=26.2"}` and `packageManager: pnpm@11.26.0` | [`package.json` @ 2.14.3](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/package.json) |
| Zigbee2MQTT is also on npm as `zigbee2mqtt` (2.14.3), with the built `dist/` and a `cli.js` binary in the package. Its GitHub releases carry no files | [npm registry](https://registry.npmjs.org/zigbee2mqtt/latest); [`package.json` `files`](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/package.json); [release 2.14.3](https://github.com/Koenkk/zigbee2mqtt/releases/tag/2.14.3) |
| **Debian trixie's `nodejs` is 20.19.2.** Forky (next Debian) has 24.22.2 | [madison: nodejs](https://qa.debian.org/madison.php?package=nodejs) |
| NodeSource's `nodistro` repo has arm64 and keeps several versions in its index (e.g. `nodejs` 24.22.1, 24.22.2, 24.22.3 for `node_24.x`). Its older docs table lists Debian only up to 12 | [NodeSource `node_24.x` index](https://deb.nodesource.com/node_24.x/dists/nodistro/main/binary-arm64/Packages); [DEV_README](https://github.com/nodesource/distributions/blob/master/DEV_README.md) |
| nodejs.org publishes `linux-arm64` builds: v24.22.3 and v22.23.5 are the newest LTS lines (2026-11-10/11) | [nodejs.org dist index](https://nodejs.org/dist/index.json) |
| Zigbee2MQTT's `network_key: GENERATE` makes a random key on first start and writes it back into the configuration file; "Changing the network_key requires re-pairing of all devices" | [Zigbee2MQTT: Zigbee network](https://www.zigbee2mqtt.io/guide/configuration/zigbee-network.html) |

- _Inference:_ installing Zigbee2MQTT in a stage means getting Node.js from NodeSource (as apt source or `TEMP_REPO`) or a nodejs.org tarball, then `npm install zigbee2mqtt@<version>` or a git checkout plus `pnpm install` under `on_chroot`. Under qemu that install runs emulated. Native modules (serial port) depend on prebuilt arm64 binaries being available. Not tried.

**The Dashboard as a static site from a GitHub Release zip:**

- A stage can `curl` the asset by tag. `https://github.com/<owner>/<repo>/releases/download/<tag>/<file>` redirects to a CDN without needing a login (tested with `curl -I` on a public release, HTTP 302).
- It can check the asset's SHA-256 `digest` that GitHub records for every Release asset ([earlier research](https://github.com/jensdenbraber/ProjectLars/blob/research/software-updates-in-place/research/software-updates-in-place.md)).
- It then unzips inside the chroot, because pi-gen's Docker image has no `unzip` (see the table above).
- _Inference:_ in the same repo, CI could instead build `dashboard/` first and hand the folder to the stage, with no download.

---

## 3. First-boot settings

### What pi-gen bakes in at build time

| Setting (config variable) | What pi-gen does | Source |
|---|---|---|
| **Hostname** (`TARGET_HOSTNAME`, default `raspberrypi`) | Writes `/etc/hostname` and a `127.0.1.1` line in `/etc/hosts` | PG [`stage1/02-net-tweaks/00-run.sh` L3–L4](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage1/02-net-tweaks/00-run.sh#L3-L4) |
| **First user** (`FIRST_USER_NAME`, default `pi`; `FIRST_USER_PASS`, default unset) | Creates the user, `--disabled-login`. Sets the password if given; "If unset, the account is locked" | PG [`stage1/01-sys-tweaks/00-run.sh` L5–L15](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage1/01-sys-tweaks/00-run.sh#L5-L15); [README L175–L186](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L175-L186) |
| **First-boot rename** (`DISABLE_FIRST_BOOT_USER_RENAME`, default `0`) | With `0`, the export runs `rename-user -f -s`, so the user "will be renamed on the first boot with a name chosen by the final user". `1` requires `FIRST_USER_PASS` (the build fails otherwise) and removes the `piwiz` autostart | PG [`export-image/01-user-rename/01-run.sh`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/01-user-rename/01-run.sh); [`build.sh` L300–L304](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L300-L304) |
| **root** | Password locked (`usermod --pass='*' root`) | PG [`stage2/01-sys-tweaks/01-run.sh` L51–L53](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/01-sys-tweaks/01-run.sh#L51-L53) |
| **Passwordless sudo** (`PASSWORDLESS_SUDO`, default `0`) | `raspi-config nonint do_sudo_pass 1` when `1` | PG [`stage2/01-sys-tweaks/01-run.sh` L41–L45](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/01-sys-tweaks/01-run.sh#L41-L45) |
| **SSH** (`ENABLE_SSH`, default `0`; `PUBKEY_SSH_FIRST_USER`; `PUBKEY_ONLY_SSH`) | Enables or disables `ssh.service`; writes the key to the first user's `authorized_keys`; turns off password login if asked | PG [`stage2/01-sys-tweaks/01-run.sh` L3–L21](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/01-sys-tweaks/01-run.sh#L3-L21) |
| **SSH host keys** | **Deleted at build time** (`rm -f …/ssh_host_*_key*`) | PG [`stage2/01-sys-tweaks/01-run.sh` L55](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/01-sys-tweaks/01-run.sh#L55) |
| **Wi-Fi country** (`WPA_COUNTRY`) | `raspi-config nonint do_wifi_country`. Without it, NetworkManager starts with `WirelessEnabled=false` | PG [`stage2/02-net-tweaks/01-run.sh` L14–L24](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/02-net-tweaks/01-run.sh#L14-L24) |
| **Wi-Fi network** | **No setting.** `WPA_ESSID`/`WPA_PASSWORD` were removed in "Remove dhcpcd and associated options" (`8dd23cb`, 2023-09-25). `build.sh` still checks `WPA_PASSWORD`'s length, but no stage reads it | PG [`8dd23cb`](https://github.com/RPi-Distro/pi-gen/commit/8dd23cb); [`build.sh` L316–L319](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L316-L319) |
| **Locale, keyboard, time zone** (`LOCALE_DEFAULT`, `KEYBOARD_KEYMAP`, `KEYBOARD_LAYOUT`, `TIMEZONE_DEFAULT`; defaults `en_GB.UTF-8`, `gb`, `Europe/London`) | debconf and config files | PG [README L144–L173](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L144-L173) |
| **cloud-init** (`ENABLE_CLOUD_INIT`, default `1`) | Installs `cloud-init` and `rpi-cloud-init-mods`. Places `meta-data`, `user-data` and `network-config` on the boot partition, all commented examples except `instance_id: rpios-image` | PG [`stage2/04-cloud-init/`](https://github.com/RPi-Distro/pi-gen/tree/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/04-cloud-init); [README L237–L239](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L237-L239) |
| **Machine ID** | Set to `uninitialized`, so systemd treats the next boot as a first boot | PG [`export-image/05-finalise/01-run.sh` L56–L58](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/05-finalise/01-run.sh#L56-L58) |

- pi-gen-action still offers `wpa-essid` and `wpa-password` inputs and writes them into the config (PGA [`action.yml` L94–L99](https://github.com/usimd/pi-gen-action/blob/57519ed0524b88eae38a16b3f2834b47abc14ac3/action.yml#L94-L99), [`src/configure.ts` L41–L45](https://github.com/usimd/pi-gen-action/blob/57519ed0524b88eae38a16b3f2834b47abc14ac3/src/configure.ts#L41-L45)). _Inference:_ on the `arm64` branch these have no effect, because no stage reads them.
- _Inference:_ a Wi-Fi network at build time would take a stage that writes a NetworkManager keyfile into `/etc/NetworkManager/system-connections/` (mode 600), or a filled-in `network-config` in `stage2/04-cloud-init/files`. Either puts the password inside the image.

### What happens at first boot

| Fact | Source |
|---|---|
| `regenerate_ssh_host_keys.service` runs on the first boot (`ConditionFirstBoot=yes`). It **removes any `/etc/ssh/ssh_host_*_key*` and runs `ssh-keygen -A`**. _Inference:_ every flashed card gets new host keys, so an SSH client that knew the Pi warns after a reflash. Keys baked into an image would be replaced unless that unit is disabled | SM [`regenerate_ssh_host_keys.service`](https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/15fa44812659b8cfab0b8605ac2b525c1277ff51/debian/raspberrypi-sys-mods.regenerate_ssh_host_keys.service) |
| A file named `ssh` or `ssh.txt` on the boot partition turns SSH on at boot (`sshswitch`) | SM [`sshswitch`](https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/15fa44812659b8cfab0b8605ac2b525c1277ff51/usr/lib/raspberrypi-sys-mods/sshswitch) |
| **The rename wizard:** on an image that boots to the desktop, `rename-user` sets desktop autologin for a temporary `rpi-first-boot-wizard` user with a `piwiz` autostart. On every image it enables `userconfig.service` (runs before lightdm), which shows a dialog on tty8 only when the Pi boots to the console. A `userconf` or `userconf.txt` file (`name:hashed-password`) on the boot partition is applied by that service without a dialog | UC [`rename-user` L40–L79](https://github.com/RPi-Distro/userconf-pi/blob/2dec0368f79b084d9def4e4cfb0cf0720d3ff30c/rename-user#L40-L79), [`userconf-service` L35–L110](https://github.com/RPi-Distro/userconf-pi/blob/2dec0368f79b084d9def4e4cfb0cf0720d3ff30c/userconf-service#L35-L110), [`userconfig.service`](https://github.com/RPi-Distro/userconf-pi/blob/2dec0368f79b084d9def4e4cfb0cf0720d3ff30c/debian/userconf-pi.userconfig.service) |
| **cloud-init** on Raspberry Pi OS reads the NoCloud seed from `file:///boot/firmware`. It leaves SSH host keys to `regenerate_ssh_host_keys.service` (`ssh_deletekeys: false`, `ssh_genkeytypes: []`). Netplan renders to NetworkManager | CIM [`99_raspberry-pi.cfg`](https://github.com/RPi-Distro/rpi-cloud-init-mods/blob/05b72290f6f6da9343296bed99d3657ff8a3fb1c/etc/cloud/cloud.cfg.d/99_raspberry-pi.cfg), [`00-network-manager-all.yaml`](https://github.com/RPi-Distro/rpi-cloud-init-mods/blob/05b72290f6f6da9343296bed99d3657ff8a3fb1c/usr/lib/netplan/00-network-manager-all.yaml) |
| Raspberry Pi: the boot partition has `meta-data`, `network-config` and `user-data`. "Netplan is now the primary source of truth for networking on Raspberry Pi OS." Users can edit the generated files on the boot partition after writing the image. The `network-config` example puts the Wi-Fi password in plain text | CINIT |
| pi-gen's `meta-data` warns that changing `instance_id` "will cause cloud-init to assume it is running on a "new" instance, and to go through first time setup again" | PG [`stage2/04-cloud-init/files/meta-data`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage2/04-cloud-init/files/meta-data) |
| `rpi-preseed` is a newer, cloud-init-free first-boot system (one TOML file on the boot partition). Its README says "Prototype. Not yet production-hardened." It is in the Raspberry Pi archive (0.2.1) but not installed by pi-gen, and the official images still declare `cloudinit-rpi` | [rpi-preseed README](https://github.com/raspberrypi/rpi-preseed); RPA; OSL |

### Raspberry Pi Imager's customisation on a custom image

| Fact | Source |
|---|---|
| Imager chooses the customisation format from the OS entry's `init_format`: `none` (the default if missing), `systemd` (`firstrun.sh`), `cloudinit`, `cloudinit-rpi`, `rpi-preseed` | IM [`doc/os_customisation_formats.md` L13–L17](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/doc/os_customisation_formats.md#L13-L17) |
| "When loading a locally-downloaded OS image file into Raspberry Pi Imager 2.x, it correctly assumes `"init_format": "none"` … To enable customisation for local images in Imager 2.x, create a local OS manifest" | IM [same file L47–L48](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/doc/os_customisation_formats.md#L47-L48) |
| In code: "Use custom" calls `setSrc(fileUrl)` with no `initFormat`, and the wizard clears hostname, user, Wi-Fi and SSH ("For custom images, customization is not supported") | IM [`src/wizard/OSSelectionStep.qml` L178–L197](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/src/wizard/OSSelectionStep.qml#L178-L197); [`src/imagewriter.cpp` L4244–L4249](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/src/imagewriter.cpp#L4244-L4249) |
| Imager 1.x assumed `systemd` for any local file. That "appears" to customise a Trixie image but is ineffective | IM [`os_customisation_formats.md` L33–L45](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/doc/os_customisation_formats.md#L33-L45) |
| **Routes that do customise a custom image:** a manifest by URL or file (App Options › Content Repository; `--repo`; a `.rpi-imager-manifest` file; an `rpi-imager://open?repo=<url>` link, since v2.0.3); or the CLI `rpi-imager --cli [--cloudinit-userdata f] [--cloudinit-networkconfig f] [--first-run-script f] <image-or-URL> <device>` | IMD; IM [`doc/local_json/README.md`](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/doc/local_json/README.md); [v2.0.3 release notes](https://github.com/raspberrypi/rpi-imager/releases/tag/v2.0.3); IM [`src/cli.cpp` L161–L163, L228–L229](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/src/cli.cpp#L228-L229) |
| The CLI picks `cloudinit` if a cloud-init file is given, otherwise `systemd`. You write the `user-data` yourself | IM [`src/cli.cpp` L228–L229](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/src/cli.cpp#L228-L229) |
| With `cloudinit`/`cloudinit-rpi`, Imager writes `meta-data` (a fresh instance ID per write), `user-data` and `network-config` to the FAT partition and appends the NoCloud datasource and instance ID to `cmdline.txt` | IM [`src/downloadthread.cpp` L2848–L2890](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/src/downloadthread.cpp#L2848-L2890) |
| The generated `user-data` uses `user:` (name, `passwd` hash or locked, `ssh_authorized_keys`) and `hostname:`. `network-config` lists `wlan0` with the SSID, `regulatory-domain` and the passphrase **in plain text**, plus `eth0` DHCP | IM [`src/customization_generator.cpp` L777–L800, L1048–L1093](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/src/customization_generator.cpp#L1048-L1093) |
| "Imager saves your customisation settings and fills them in the next time you write an image." **Clear** removes saved hostname, Wi-Fi and user credentials | IMD |
| Third-party images hosted outside Raspberry Pi (SatNOGS, files named `…-raspios-SatNOGS-arm64-lite.img.xz` on GitLab) already appear in Imager's list with `init_format: cloudinit-rpi` | OSL |
| pi-gen now writes an `<image>.os.json` fragment for Imager: `image_filename`, `release_date`, `extract_size`, `extract_sha256`, `image_download_size`, `image_download_sha256`, `kernel_version`, `debian_version`. It has no `name`, `url`, `devices` or `init_format` ("the URL is added at deploy time") | PG [`export-image/05-finalise/01-run.sh` L177–L189](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/05-finalise/01-run.sh#L177-L189) |

**Where secrets can enter, in summary** (each row is a mechanism, not a recommendation):

| When | Mechanism | Covers | Where the secret ends up |
|---|---|---|---|
| Build time | pi-gen config (`FIRST_USER_PASS`, `PUBKEY_SSH_FIRST_USER`, `TARGET_HOSTNAME`, `WPA_COUNTRY`); a custom stage for Wi-Fi or other files | User, password, SSH key, hostname, Wi-Fi country; Wi-Fi network only via your own stage | Inside the image file, so in every copy of it, published or not |
| Flash time | Imager with a manifest (`init_format: cloudinit-rpi`), or Imager's CLI with your own `user-data` | Hostname, user and password, SSH key, Wi-Fi network and country, locale, time zone | The card's boot partition and the Imager computer's saved settings |
| After flashing, before first boot | Edit `user-data` / `network-config` on the FAT partition; or drop `ssh` and `userconf.txt` | Same as above (cloud-init); SSH on; user and password | The card's boot partition |
| First boot | The rename wizard (`piwiz` on the desktop, or the tty dialog) | User and password | On the Pi |

- _Inference:_ for the flash-time routes to work, the pi-gen build must keep `ENABLE_CLOUD_INIT=1` (the default), and a stage must not overwrite `user-data`/`network-config` with real values.
- **Not traced:** how cloud-init's `user:` interacts with the first-boot rename wizard on a pi-gen image. The `systemd` route calls `userconf`, which runs `cancel-rename` (UC [`userconf` L46](https://github.com/RPi-Distro/userconf-pi/blob/2dec0368f79b084d9def4e4cfb0cf0720d3ff30c/userconf#L46)). For cloud-init this wasn't found.

---

## 4. Building

### Requirements

| Fact | Source |
|---|---|
| pi-gen runs on Debian-based systems after 2017. "On other Linux distributions it may be possible to use the Docker build" | PG [README L14–L18](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L14-L18) |
| "qemu is only used outside a native build environment, which is not supported." `build.sh` prints "WARNING: Only a native build environment is supported. Checking emulated support..." on non-arm64 hosts, then continues if binfmt works | PG [README L31–L34](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L31-L34), [`build.sh` L279–L292](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L279-L292) |
| Must run as root. The path must not contain spaces | PG [`build.sh` L145–L157](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L145-L157) |
| `WORK_DIR` "stores a complete copy of the target system for each build stage, amounting to tens of gigabytes". "If your working directory is on an NTFS partition you probably won't be able to build" | PG [README L102–L110](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L102-L110) |

### In Docker

| Fact | Source |
|---|---|
| `build-docker.sh` builds an image `FROM debian:trixie` with pi-gen's tools, copies the pi-gen folder into it, and runs `build.sh` in a **`--privileged`** container. Extra `docker run` options go in `PIGEN_DOCKER_OPTS` | PG [`build-docker.sh` L85, L98–L123](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build-docker.sh#L85-L123), [`Dockerfile`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/Dockerfile); [README L340–L343](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L340-L343) |
| "The isolation is not complete due to the need to use some kernel level services for arm emulation (binfmt) and loop devices (losetup)." "Docker builds need nothing else on the host": if the host's arm64 `binfmt_misc` entry doesn't work, the container registers its own `qemu-aarch64` for the build | PG [README L300–L305, L336–L338, L466–L469](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L336-L338); [`build-docker.sh` L108–L119](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build-docker.sh#L108-L119) |
| Rebuilding only a changed last stage: `SKIP` in earlier stages, then `PRESERVE_CONTAINER=1 CONTINUE=1 CLEAN=1 ./build-docker.sh` | PG [README L413–L428](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L413-L428) |
| The Docker image has no `bmaptool` or `syft`, and the export makes a `.bmap` or SBOM only if they exist. _Inference:_ Docker builds produce neither | PG [`Dockerfile`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/Dockerfile); [`export-image/05-finalise/01-run.sh` L94–L122](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/05-finalise/01-run.sh#L94-L122) |

### On GitHub Actions

| Fact | Source |
|---|---|
| Standard runners for public repos: Linux x64 **and Linux arm64** (`ubuntu-24.04-arm`, `ubuntu-22.04-arm`, `ubuntu-26.04-arm`), each 4 CPUs, 16 GB RAM, **14 GB SSD**. "Use of the standard GitHub-hosted runners is free and unlimited on public repositories" | [GitHub-hosted runners reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) |
| "Each job in a workflow can run for up to 6 hours of execution time." Cache storage: 10 GB per repository | [Actions limits](https://docs.github.com/en/actions/reference/limits) |
| **`usimd/pi-gen-action`** wraps `build-docker.sh`. It clones pi-gen at `pi-gen-version` (a branch or tag, **default `arm64`**) and mounts custom stage folders into the container. Its inputs mirror pi-gen's config | PGA [`action.yml` L145–L150](https://github.com/usimd/pi-gen-action/blob/57519ed0524b88eae38a16b3f2834b47abc14ac3/action.yml#L145-L150), [`src/pi-gen.ts` L59–L82, L168–L173](https://github.com/usimd/pi-gen-action/blob/57519ed0524b88eae38a16b3f2834b47abc14ac3/src/pi-gen.ts#L168-L173) |
| "ARM-based runners are especially attractive to cut down on build times as they do not require QEMU" | PGA [README L13–L17](https://github.com/usimd/pi-gen-action/blob/57519ed0524b88eae38a16b3f2834b47abc14ac3/README.md#L13-L17) |
| `increase-runner-disk-size` removes runner software to "reclaim about 30 GB" ("benchmark is the full image including a desktop environment"). `enable-pigen-cache` stores the work folder in the Actions cache; "a single cache can easily consume half the free (10GB) GHA cache volume". On QEMU, "up to an hour only for `stage2`" | PGA [`action.yml` L163–L174](https://github.com/usimd/pi-gen-action/blob/57519ed0524b88eae38a16b3f2834b47abc14ac3/action.yml#L163-L174); [README L341–L351, L388–L400](https://github.com/usimd/pi-gen-action/blob/57519ed0524b88eae38a16b3f2834b47abc14ac3/README.md#L341-L351) |
| Its README also sketches an `apt-cacher-ng` proxy on the runner, with the cache kept in `actions/cache` | PGA [README L412–L445](https://github.com/usimd/pi-gen-action/blob/57519ed0524b88eae38a16b3f2834b47abc14ac3/README.md#L412-L445) |

**Measured build times (pi-gen-action's own integration tests).** Each builds trixie arm64 stages 0–2 plus a small test stage (installs `curl` and `nodejs`), compressed with xz level 1. **That is Lite-sized, not a desktop image.** Times are from the GitHub API for each job and its log groups:

| Run (date) | Runner | Work-folder cache | stage0 | stage2 | Export + compress | pi-gen total | Whole job |
|---|---|---|---|---|---|---|---|
| [46143742627](https://github.com/usimd/pi-gen-action/actions/runs/46143742627) (2026-11-28) | `ubuntu-24.04-arm` (native) | none found | 1:20 | 0:49 | ~1:33 | **~4:40** | **8:03** |
| [44068006310](https://github.com/usimd/pi-gen-action/actions/runs/44068006310) (2026-11-17) | `ubuntu-24.04-arm` (native) | none found | 1:21 | 0:49 | ~1:36 | ~4:45 | 8:01 |
| [46144778094](https://github.com/usimd/pi-gen-action/actions/runs/46144778094) (2026-11-28) | `ubuntu-latest` x64 (qemu) | none found | 9:10 | 7:14 | ~5:21 | **~24:15** | **28:38** |
| [43465798142](https://github.com/usimd/pi-gen-action/actions/runs/43465798142) (2026-11-13) | `ubuntu-latest` x64 (qemu) | restored | 22:14 | 22:12 | ~12:46 | ~63:00 | **70:43** |

- Arm64 runs that restored the cache took about as long as those that didn't (e.g. [44097051717](https://github.com/usimd/pi-gen-action/actions/runs/44097051717): job 9:57).
- After the build, `df` on those runners showed `/dev/root` 145 GB with 25–32 GB used. That is with `increase-runner-disk-size`; GitHub documents 14 GB.
- No measured time was found for a desktop (stage 3–4) build on either runner type.

### On a Windows laptop

| Fact | Source |
|---|---|
| A WSL2 (Ubuntu 24.04) build on the `arm64` branch failed in `debootstrap` with the work folder under `/mnt/c/…`. A pi-gen maintainer: "I think the issue is that you're trying to build on an ntfs filesystem." The reporter: "That was it!" | [pi-gen issue #873](https://github.com/RPi-Distro/pi-gen/issues/873) |
| The README's NTFS warning and "tens of gigabytes" (see Requirements) | PG [README L102–L110](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L102-L110) |

- _Inference:_ an x86 laptop builds through qemu, like the x64 runner above, so expect times of the same order or slower.
- **Not verified:** Docker Desktop on Windows: privileged containers, loop devices, binfmt.

---

## 5. Publishing

| | **Workflow artifact** | **Release asset** |
|---|---|---|
| Size | No per-artifact maximum stated. Plan storage quotas (500 MB on Free) are described for private repositories; the docs don't say whether they apply to public ones | **Each file under 2 GiB**. "There is no limit on the total size of a release, nor bandwidth usage." Up to 1000 assets per release |
| Lifetime | 1–90 days, default 90 | No expiry stated |
| Download | **Needs a login:** the REST download of a public repo's artifact without a token returned **HTTP 401** (tested 2026-11-30). The REST API serves it only as a zip | **No login:** `releases/download/<tag>/<file>` returned **HTTP 302** to a CDN without a token (tested 2026-11-30) |
| Source | [Actions limits](https://docs.github.com/en/actions/reference/limits); [billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions); [upload-artifact README](https://github.com/actions/upload-artifact/blob/main/README.md); [REST: download an artifact](https://docs.github.com/en/rest/actions/artifacts#download-an-artifact) | [About releases](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases) |

- **Compression in pi-gen:**
  - `DEPLOY_COMPRESSION` is `none`, `zip` (the default), `gz` or `xz`, at `COMPRESSION_LEVEL` 0–9 (default 6). `xz` runs multi-threaded with half the memory as its limit.
  - The export writes the image, `.info` (package list), `.os.json` and, if the tools exist, `.bmap` and an SBOM.
  - Source: PG [README L116–L137](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L116-L137), [`export-image/05-finalise/01-run.sh` L145–L199](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/05-finalise/01-run.sh#L145-L199).
- **Official image sizes against the 2 GiB limit:** the 64-bit desktop `.img.xz` is 1.18 GB and Full is 2.06 GB (just under 2 GiB = 2.147 GB) (OSL).
- **Raspberry Pi Imager:**
  - "Use custom" accepts `.img`, `.wic`, `.zip`, `.gz`, `.xz` and `.zst` (IMD).
  - It writes from a URL when a manifest's `url` points at one, or with `--cli <URL> <device>` (IMD).
  - Its downloader follows up to 10 redirects (IM [`src/downloadthread.cpp` L732–L733](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/src/downloadthread.cpp#L732-L733)).
  - A manifest entry needs `name`, `description`, `icon`, `url`, `extract_size`, `extract_sha256`, `image_download_size`, `release_date` and `devices` ([schema notes](https://github.com/raspberrypi/rpi-imager/blob/3f3cf661e54f5be4e398c0506b6619864b183cf9/doc/schema-notes.md)). The Pi 4's device tag is `pi4-64bit` (OSL).
- _Inference:_ a Release could carry the `.img.xz` and a manifest pointing at its download URL, with `init_format: cloudinit-rpi`. Imager could then flash it from the Release and offer customisation.

---

## 6. Reproducibility

| Fact | Source |
|---|---|
| pi-gen can be pinned by tag (one per release) or commit. pi-gen-action's `pi-gen-version` takes a branch or tag; the action itself can be pinned (`@v2.0.0` or a commit) | [pi-gen tags](https://github.com/RPi-Distro/pi-gen/tags); PGA [`action.yml` L145–L150](https://github.com/usimd/pi-gen-action/blob/57519ed0524b88eae38a16b3f2834b47abc14ac3/action.yml#L145-L150) |
| **Packages are not pinned by pi-gen.** Stage 0 bootstraps from `http://deb.debian.org/debian/`; apt sources are the live Debian and Raspberry Pi archives; the export runs `apt-get update` and `apt-get -y dist-upgrade` again | PG [`stage0/prerun.sh` L9](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage0/prerun.sh#L9), [`stage0/00-configure-apt/files/debian.sources`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/stage0/00-configure-apt/files/debian.sources), [`export-image/02-set-sources/01-run.sh` L6–L10](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/02-set-sources/01-run.sh#L6-L10) |
| _Inference from the above:_ building tag `2026-10-06-raspios-trixie-arm64` today gives today's packages, not 2026-10-06's. For example, the browser removal came from the archive's `rpd-applications`, not from pi-gen | same; RN |
| Debian's apt (trixie) has a `Snapshot:` option: "allows selecting an earlier version of the archive from the snapshot service", with IDs like `20220102T030405Z` | [`sources.list(5)`, trixie](https://manpages.debian.org/trixie/apt/sources.list.5.en.html) |
| **The Raspberry Pi archive index lists one version of each package checked** (e.g. one `chromium`). Its pool keeps older `.deb` files (140 `chromium` arm64 files on 2026-11-30). No snapshot service was found under `archive.raspberrypi.com` | RPA; [pool/main/c/chromium](http://archive.raspberrypi.com/debian/pool/main/c/chromium/); [archive root](http://archive.raspberrypi.com/debian/) |
| What an image records: `/etc/rpi-issue` and `/boot/firmware/issue.txt` hold `PI_GEN_RELEASE`, `IMG_DATE`, `PI_GEN`, `PI_GEN_REPO`, `GIT_HASH` and the stage. All five can be set from outside; `GIT_HASH` defaults to pi-gen's own commit. The `.info` file lists `dpkg -l` | PG [`scripts/common` L111–L113](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/scripts/common#L111-L113), [`build.sh` L179–L190, L225](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L179-L190), [`export-image/05-finalise/01-run.sh` L67–L91](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/05-finalise/01-run.sh#L67-L91) |
| Own software can be pinned by version: Zigbee2MQTT by npm version or git tag; Node.js by NodeSource package version or nodejs.org tarball; the Dashboard by Release tag plus the asset's digest | sources in [section 2](#software-that-isnt-in-debian) |
| `IMG_DATE` defaults to the build day and goes into the file name | PG [`build.sh` L188–L190](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L188-L190) |

- No `SOURCE_DATE_EPOCH` or other reproducible-build switch exists in pi-gen (searched the tree).

---

## Gaps and open questions

- **Build time and size of an image like Lars's** (desktop stage, Chromium, Node.js, Zigbee2MQTT): nothing measured. All measured times are Lite-sized.
- **Desktop builds on a 14 GB runner:** pi-gen-action's runners showed far more disk after cleanup. Whether a stage-4 image fits without `increase-runner-disk-size` wasn't checked.
- **Workflow artifact storage on public repos:** GitHub's billing page describes storage quotas only for private repos.
- **cloud-init `user:` against the rename wizard** on a pi-gen image: not traced.
- **Stage 3 without `piwiz`** while the rename is on: an inference from the package lists, not tried.
- **Docker Desktop on Windows** for `build-docker.sh`: not verified.
- **Zigbee2MQTT's native modules** under qemu or on arm64 when installed in a chroot: not tried.
- **Node.js 20 and Zigbee2MQTT:** the docs say 20 or higher, while 2.14.3's `engines` lists `^22.2.0 || ^24 || <=26.2`. The last clause would also match 20. Which one Zigbee2MQTT enforces at start wasn't checked.

### What only the Pi in Lars can answer

From [Survey the Pi and Panel in Lars](https://github.com/jensdenbraber/ProjectLars/issues/84):

- the SD card's size (the desktop image is 5.8 GB before growing);
- whether a cable or a screen and keyboard is at hand for a first boot;
- the Panel model and its `config.txt` needs;
- the Zigbee coordinator's model and serial device;
- the OS release running today.
