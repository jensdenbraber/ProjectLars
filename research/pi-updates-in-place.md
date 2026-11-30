# Updating a Raspberry Pi in place, or reflashing it

Research for [Updating a Raspberry Pi in place, or reflashing it](https://github.com/jensdenbraber/ProjectLars/issues/131), on the map [One repo and a Pi image for Lars's software](https://github.com/jensdenbraber/ProjectLars/issues/129). It maps the options for [Updating Lars's Pi: in place or by reflash](https://github.com/jensdenbraber/ProjectLars/issues/138). It designs nothing and picks no winner.

It builds on two earlier pieces of research and doesn't repeat them:

- [Updating Lars's software without a laptop](https://github.com/jensdenbraber/ProjectLars/issues/115) ([findings](https://github.com/jensdenbraber/ProjectLars/blob/research/software-updates-in-place/research/software-updates-in-place.md)): an updater on the Pi that pulls the Dashboard's Release zip when online, checks its digest and swaps a symlink atomically. Also packages, Podman auto-update and RAUC in brief.
- [Serving the app and running a kiosk on a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/issues/83) ([findings](https://github.com/jensdenbraber/ProjectLars/blob/research/pi-serving-and-kiosk/research/pi-serving-and-kiosk.md)): the overlay file system in one row.

**Checked:** 2026-11-30. Versions, dates and line numbers are as of that day. Source links point at fixed tags or commits where the source has them.

**Method:**

- Read Raspberry Pi's documentation source at [`fe7c672`](https://github.com/raspberrypi/documentation/tree/fe7c672593752469d928e89f8d87d99bb6bc0a25) (2026-11-23), and Raspberry Pi's white paper [Making a more resilient file system](https://pip.raspberrypi.com/documents/RP-003610-WP) (release 3, 7 Aug 2026).
- Read the source of Raspberry Pi Imager [`v2.0.12`](https://github.com/raspberrypi/rpi-imager/tree/v2.0.12), raspi-config [`22cea75`](https://github.com/RPi-Distro/raspi-config/tree/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02), pi-gen [`af8df1c`](https://github.com/RPi-Distro/pi-gen/tree/af8df1c0e183ad3cdf015efa2be0c874f5b07edf) (the commit that built the 2026-11-30 Raspberry Pi OS image), rpi-image-gen [`v2.9.0`](https://github.com/raspberrypi/rpi-image-gen/tree/v2.9.0), and Debian trixie's `overlayroot` ([cloud-initramfs-tools 0.18.debian14](https://sources.debian.org/src/cloud-initramfs-tools/0.18.debian14/overlayroot/)).
- Read the docs and source of RAUC [`v1.15.2`](https://github.com/rauc/rauc/tree/v1.15.2), Mender (client [`5.2.1`](https://github.com/mendersoftware/mender/tree/5.2.1), mender-convert [`5.3.1`](https://github.com/mendersoftware/mender-convert/tree/5.3.1)), SWUpdate [`2026.05.2`](https://github.com/sbabic/swupdate/tree/2026.05.2), and the official docs or man pages of rsync, dpkg, apt, Ansible, Docker and Zigbee2MQTT ([`2.14.3`](https://github.com/Koenkk/zigbee2mqtt/tree/2.14.3)).
- Read the package list of the [2026-11-30 Raspberry Pi OS (64-bit) image](https://downloads.raspberrypi.com/raspios_arm64/images/raspios_arm64-2026-11-30/2026-11-30-raspios-trixie-arm64.info) and the image sizes in [Imager's OS list](https://downloads.raspberrypi.com/os_list_imagingutility_v4.json).
- **Nothing was run on Lars's Pi, and nothing was tried on any Pi.** Anything not read in a source is marked _inference_ or _not verified_ and collected under [Open gaps](#open-gaps).

**Effort scale** (judgement, the same as in the earlier research, for one person who knows the stack, in spare time): **S** = an evening to a day. **M** = a weekend to a few days. **L** = a week or more.

## The question

How can the software and configuration on a Raspberry Pi in a camper that's usually offline be updated, short of reflashing it, and how does each way compare with reflashing?

- **Reflashing:** what Raspberry Pi Imager writes, how long a reflash takes, what's lost.
- **In-place options:** a laptop on the Pi's Wi-Fi pushing over SSH (rsync, a script, Ansible); Debian packages; pulling a GitHub Release when online; image-based A/B updaters (RAUC, Mender, SWUpdate, `tryboot`); containers.
- **For each:** what it needs on the laptop and on the Pi, how to roll back, what a power cut halfway does, and how the running Pi and the image's source stay in step (drift).
- **The overlay file system:** power-cut safety against persistence, and how updates work while it's on.

## Answer in brief

- **A reflash replaces everything on the card.** Imager wipes the first and last megabyte of the card (the partition tables), writes the image from the start, then reads it back to check it. Anything on the card that isn't in the image is gone: Zigbee2MQTT's pairings, History, the Pin mapping, the SSH host keys, and every change made in place since the image was built. Writing the 5.8 GB Raspberry Pi OS desktop image takes about 3 minutes at the 30 MB/s a V30 card guarantees, or about 10 minutes at a Class 10 card's 10 MB/s (_calculation_), plus verification and the first boot. The card has to come out of the Pi and into a laptop. Writing to a second card keeps the old card as the rollback (_inference_).
- **Raspberry Pi recommends a reflash for a new major release** (such as Bookworm to Trixie) and apt for everything within a release, including the kernel and firmware.
- **A laptop on Lars's Wi-Fi pushing over SSH** (scp, rsync, a script, Ansible) needs only SSH switched on in the image. rsync and Python are already in it. None of these has rollback or power-cut safety built in: rsync replaces files one at a time. The safe pattern is the one from the earlier research: unpack into a new folder, then swap a symlink atomically. On a Windows laptop, Ansible needs WSL.
- **Debian packages** add versions, `dpkg --verify` and clean removal. An interrupted install leaves the package marked half-installed, and `dpkg --configure -a` finishes it. They can be pushed as files, read from a folder as a local repository, or pulled from an own apt repository when online. OS packages for an offline Pi can travel with **apt-offline**, which lets an online machine (even Windows) download what the offline Pi needs.
- **Pulling a GitHub Release** needs internet on the Pi. The earlier research covers it.
- **A/B image updaters are the only routes where a power cut or a bad update can't leave the Pi unbootable.** The update goes into the second slot, and the old slot boots again if the new one fails. All of them need a different partition layout, so one more reflash to set up, and a boot-loader integration:
  - **Raspberry Pi's own route** (the bootloader's `tryboot` flag, images from **rpi-image-gen**, deployment through **Raspberry Pi Connect**) supports the Pi 4. But it's built on rpi-image-gen rather than pi-gen, is marked experimental, and each deployment goes through Connect, which needs internet.
  - **Mender** converts a Raspberry Pi OS image into an A/B image with U-Boot and can install an update from a local file with no server.
  - **RAUC and SWUpdate** are in Debian, but they document Raspberry Pi integration only through Yocto, Buildroot or U-Boot. SWUpdate has a built-in web page for uploading an update from a browser.
- **Containers** could carry Mosquitto, Zigbee2MQTT and a pin service, but not the kiosk or the OS (_inference_). Offline, images travel as `docker save` tar files. Neither Docker nor Podman is in the image.
- **The overlay file system** from raspi-config installs `overlayroot` and adds `overlayroot=tmpfs` to `cmdline.txt`.
  - The root partition is then mounted read-only and every write goes to RAM. Nothing the running Pi writes reaches the card, and all of it is gone at the next reboot.
  - By default (`recurse=1`) it also turns every other ext4 file system in `fstab` read-only, so a data partition only keeps its writes if it's set to `recurse=0`. The FAT boot partition stays writable unless it's write-protected separately.
  - **Updating with it on:** `sudo overlayroot-chroot` opens a writable view of the real root. Otherwise: switch it off, reboot, update, switch it on, reboot.
- **Drift:**
  - A reflash or an A/B update rebuilds everything except the data from the image, so the running Pi matches `pi/`.
  - Every in-place route can drift: a change made on the Pi that never reaches `pi/` is lost at the next reflash, and a change in `pi/` that was never pushed is missing on the Pi.
  - Ansible's `--check --diff`, `dpkg --verify`, etckeeper and the package list pi-gen writes next to each image can show the difference.
  - With the overlay on, a change made by hand disappears at the next reboot (_inference_).

## 1. Reflashing

### What Imager writes

| Fact | Source |
|---|---|
| Imager "erases all data" on the chosen device and asks you to confirm with "I understand, erase and write". After writing, it reads the card back: verification "checks that the image on your storage device matches the original". It can be skipped | [`write-an-image.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/imager/write-an-image.adoc?plain=1) |
| **Before writing, Imager zeroes the first and the last megabyte of the device.** The end is zeroed because it "may have GPT backup table". On Windows it first cleans the disk with direct IOCTLs, falling back to `diskpart` | Imager [`downloadthread.cpp` L532, L567, L582](https://github.com/raspberrypi/rpi-imager/blob/v2.0.12/src/downloadthread.cpp#L532-L600), [L296–L304](https://github.com/raspberrypi/rpi-imager/blob/v2.0.12/src/downloadthread.cpp#L296-L304) |
| It then writes the image as one stream from the start of the device. The image carries its own partition table, so after writing the card has the image's partitions and nothing else (_inference from the code and from pi-gen's image layout below_) | as above |
| It can skip writing 4 KB blocks that are all zeros, but the source says this is "only enabled when there is no expected hash for post-write verification" | Imager [`downloadthread.cpp` L1063–L1086](https://github.com/raspberrypi/rpi-imager/blob/v2.0.12/src/downloadthread.cpp#L1063-L1086) |
| **"Use custom"** writes an image file from the laptop: `.img`, `.wic`, or compressed `.zip`, `.gz`, `.xz`, `.zst`. Imager only offers customisation for an image that declares support for it. Whether a pi-gen image does is [Building a Raspberry Pi OS image with pi-gen](https://github.com/jensdenbraber/ProjectLars/issues/130)'s question | [`write-an-image.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/imager/write-an-image.adoc?plain=1) |
| A command-line mode, `rpi-imager --cli <image> <device>`, writes without the GUI. It takes `--sha256`, `--disable-verify`, `--first-run-script` and cloud-init files. It "doesn't ask for confirmation". On Windows it needs Administrator rights | [`command-line.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/imager/command-line.adoc?plain=1) |
| A pi-gen image has an MBR partition table with two partitions: a 512 MiB FAT32 boot partition at 8 MiB, then an ext4 root sized to its contents plus 20 % and 200 MiB | pi-gen [`export-image/prerun.sh` L12–L33](https://github.com/RPi-Distro/pi-gen/blob/af8df1c0e183ad3cdf015efa2be0c874f5b07edf/export-image/prerun.sh#L12-L33) |
| **On first boot the root partition grows to fill the card:** pi-gen puts `resize` in `cmdline.txt` and enables `rpi-resize` | pi-gen [`stage1/.../cmdline.txt`](https://github.com/RPi-Distro/pi-gen/blob/af8df1c0e183ad3cdf015efa2be0c874f5b07edf/stage1/00-boot-files/files/cmdline.txt), [`stage2/01-sys-tweaks/01-run.sh` L31](https://github.com/RPi-Distro/pi-gen/blob/af8df1c0e183ad3cdf015efa2be0c874f5b07edf/stage2/01-sys-tweaks/01-run.sh#L31) |
| **Network Install** (Pi 4 and later) reinstalls from the Pi itself with no laptop, but needs "a wired internet connection through an Ethernet cable", a display and a keyboard. "Network Install doesn't support Wi-Fi" | [`network-install.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/imager/network-install.adoc?plain=1) |

Whether a third partition placed after the image's end could survive a reflash, given the zeroed last megabyte and the resize on first boot, is the question of [Keeping Zigbee2MQTT and Mosquitto data across a reflash](https://github.com/jensdenbraber/ProjectLars/issues/132).

### How long a reflash takes

Nothing was timed. These are the inputs:

| Fact | Source |
|---|---|
| Raspberry Pi OS (64-bit), the desktop image, released 2026-11-30: **1.18 GB** to download (`.img.xz`), **5.81 GB** written to the card. Lite: 0.54 GB and 3.10 GB | [Imager OS list](https://downloads.raspberrypi.com/os_list_imagingutility_v4.json) (`image_download_size`, `extract_size`) |
| "symbols with a number indicate minimum writing speed": Class 10 means at least 10 MB/s | [SD Association: speed class](https://www.sdcard.org/developers/sd-standard-overview/speed-class/) |
| Raspberry Pi's own SD cards are rated C10, U3, V30 and A2 | [`sd-cards/about.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/accessories/sd-cards/about.adoc?plain=1) |
| Imager: "Each stage can take several minutes, depending on the size of the image and the speed of your storage device" (the stages are writing and verifying) | [`write-an-image.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/imager/write-an-image.adoc?plain=1) |
| First boot: "This can take a few minutes" | [Getting started](https://www.raspberrypi.com/documentation/computers/getting-started.html) |

- **Writing 5.81 GB** takes about 3.2 minutes at 30 MB/s and about 9.7 minutes at 10 MB/s (_calculation from the minimum speeds_). Lars's image will be larger by whatever `pi/` adds (_inference_). Its size is for [Building a Raspberry Pi OS image with pi-gen](https://github.com/jensdenbraber/ProjectLars/issues/130).
- **A whole reflash** also includes getting the card out of the Pi and into the laptop, verification, putting it back, the first boot, and restoring the data that must survive (_inference_). How that restore works is [Pi data that survives a reflash](https://github.com/jensdenbraber/ProjectLars/issues/139)'s decision.

### What a reflash loses

Everything on the card that isn't in the image. On Lars's Pi that would be (_inference, from the map's lists_):

- **Data:** Zigbee2MQTT's pairings and network key, Mosquitto's retained messages and with them History, the Pin mapping, logs, and the last saved time (the Pi 4 has no real-time clock, per [Serving the app and running a kiosk on a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/issues/83)). Which of these must survive, and where, is [Keeping Zigbee2MQTT and Mosquitto data across a reflash](https://github.com/jensdenbraber/ProjectLars/issues/132) and [Pi data that survives a reflash](https://github.com/jensdenbraber/ProjectLars/issues/139).
- **The SSH host keys.** pi-gen deletes them when it builds the image ([`01-run.sh` L55](https://github.com/RPi-Distro/pi-gen/blob/af8df1c0e183ad3cdf015efa2be0c874f5b07edf/stage2/01-sys-tweaks/01-run.sh#L55)), so each reflash makes new ones on first boot, and the laptop's `ssh` warns that the host key changed (_inference_).
- **Every change made in place** since the image was built, including any fix made by hand on the Pi.

Raspberry Pi's own advice for a new major release is a reflash: "Rather than an in-place upgrade on your existing boot media, we strongly recommend that you use a clean install", using Imager "to flash a new OS image onto new boot media". It warns that this "permanently deletes all files on the storage device" ([`os/updating.adoc` L157–L171](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/os/updating.adoc?plain=1#L157-L171)).

## 2. In-place options

### What the image already has

The 2026-11-30 Raspberry Pi OS (64-bit) image ([package list](https://downloads.raspberrypi.com/raspios_arm64/images/raspios_arm64-2026-11-30/2026-11-30-raspios-trixie-arm64.info)):

- **Has:** `openssh-server` 10.0, `rsync` 3.5.0, `python3` 3.13.5, `git` 2.47.3, `curl` 8.14.1, `dpkg` 1.22.22, `apt` 3.0.4, `systemd` 257.13, `rpi-connect` 2.15.0, `rpi-imager` 2.0.12, `cloud-init`.
- **Doesn't have:** `overlayroot`, `rpi-connect-ota`, Ansible, Docker, Podman, RAUC, SWUpdate, Mender, `apt-offline`, etckeeper, `unattended-upgrades`.
- **SSH is a build choice:** pi-gen runs `systemctl enable ssh` only if `ENABLE_SSH=1`, can install a public key for the first user (`PUBKEY_SSH_FIRST_USER`), and can switch off password logins (`PUBKEY_ONLY_SSH`) ([`01-run.sh` L3–L21](https://github.com/RPi-Distro/pi-gen/blob/af8df1c0e183ad3cdf015efa2be0c874f5b07edf/stage2/01-sys-tweaks/01-run.sh#L3-L21)).

### A laptop on Lars's Wi-Fi pushing over SSH

| Fact | Source |
|---|---|
| **rsync's default** is "creating a new copy of the file and moving it into place when it is complete". `--inplace` instead leaves "the file's data … in an inconsistent state during the transfer" | [rsync(1)](https://download.samba.org/pub/rsync/rsync.1) |
| **`--delay-updates`** keeps every updated file in a holding directory (`.~tmp~`) "until the end of the transfer, at which time all the files are renamed into place in rapid succession. This attempts to make the updating of the files a little closer to atomic." It needs room for an extra copy, and points to an `atomic-rsync` support script that is "even closer to atomic" | [rsync(1)](https://download.samba.org/pub/rsync/rsync.1) |
| By default rsync "will delete any partially transferred file if the transfer is interrupted" | [rsync(1)](https://download.samba.org/pub/rsync/rsync.1) |
| `--backup-dir` keeps every replaced or deleted file in a given directory. `--link-dest` hard-links unchanged files from an earlier copy, so a full new folder costs only the changed files | [rsync(1)](https://download.samba.org/pub/rsync/rsync.1) |
| Atomic switch: `rename()` replaces a symlink with "no point at which another process … will find it missing" | [Updating Lars's software without a laptop: building blocks](https://github.com/jensdenbraber/ProjectLars/blob/research/software-updates-in-place/research/software-updates-in-place.md#building-blocks) |
| Windows has an in-box OpenSSH client (`ssh`, `scp`, `sftp`) as a Feature on Demand. rsync isn't part of it, so on Windows rsync would run under WSL or a port (_not verified_) | [Microsoft Learn: OpenSSH](https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh_install_firstuse) |
| **Ansible:** the control node can be "nearly any UNIX-like machine with Python installed", including "Windows under a Windows Subsystem for Linux (WSL) distribution". "Windows without WSL is not natively supported as a control node." The managed node needs Python and an SSH login, not Ansible itself | [Ansible: installation](https://docs.ansible.com/ansible/latest/installation_guide/intro_installation.html) |
| Ansible check mode: "Ansible runs without making any changes on remote systems". Diff mode "provides before-and-after comparisons". "Modules that do not support check mode report nothing and do nothing" | [Ansible: check mode](https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_checkmode.html) |
| Ansible's `community.general.chroot` connection runs tasks in "an existing chroot on the Ansible controller" | [Ansible: chroot connection](https://docs.ansible.com/ansible/latest/collections/community/general/chroot_connection.html) |

- **What a power cut halfway does:**
  - **rsync:** each file is either old or new, but the set can be a mix of old and new files (_inference from the default method_).
  - **A script:** depends on the script.
  - **Ansible:** tasks run one after another, so a cut leaves the first tasks done and the rest not. Running the playbook again finishes the job (_inference_).
  - **The safe pattern** is a whole new folder followed by one symlink swap, as the earlier research found for the Dashboard.
- **Rollback:** none built in. Kept copies (`--backup-dir`, versioned folders) or re-pushing an older commit of `pi/` are the ways back (_inference_).
- **Drift:** nothing stops a hand-made change on the Pi. If every push comes from a commit of `pi/`, the Pi matches that commit for the files pushed (_inference_). With Ansible, `--check --diff` lists what differs. The chroot connection suggests the same playbook could also build the image's root file system, but that's untested (_inference_).

### Debian packages

| Fact | Source |
|---|---|
| dpkg's package states include **half-installed** ("The installation of the package has been started, but not completed for some reason"), **unpacked** and **half-configured** | [dpkg(1), trixie](https://manpages.debian.org/trixie/dpkg/dpkg.1.en.html) |
| `dpkg --configure -a`: "all unpacked but unconfigured packages are configured". `dpkg --audit` finds "packages that have been installed only partially" | [dpkg(1)](https://manpages.debian.org/trixie/dpkg/dpkg.1.en.html) |
| The `unsafe-io` force option means "not performing file system syncs before file renames", so by default dpkg syncs before it renames files into place (_inference from the option's wording_) | [dpkg(1)](https://manpages.debian.org/trixie/dpkg/dpkg.1.en.html) |
| `dpkg --verify` compares installed files with the package database. "Currently the only functional check performed is an md5sum verification of the file contents" | [dpkg(1)](https://manpages.debian.org/trixie/dpkg/dpkg.1.en.html) |
| **Configuration files** changed on the Pi make dpkg prompt when a new package changes them too. `--force-confold`, `--force-confnew` and `--force-confdef` decide without a prompt | [dpkg(1)](https://manpages.debian.org/trixie/dpkg/dpkg.1.en.html) |
| apt's `file:` scheme "allows an arbitrary directory in the file system to be considered an archive", for "local mirrors or archives". `trusted=yes` skips signature checks and "should therefore only be used in a local and trusted context (if at all)" | [sources.list(5)](https://manpages.debian.org/trixie/apt/sources.list.5.en.html) |
| An older version can be installed with `package=version` if it's still available. An own apt repository needs packaging, hosting and a signing key (**M–L**) | [Updating Lars's software without a laptop: options](https://github.com/jensdenbraber/ProjectLars/blob/research/software-updates-in-place/research/software-updates-in-place.md#options) |
| **apt-offline** (1.8.6 in trixie) makes a "signature" on the offline machine. Another machine "connected to the internet (which need not be a Debian box and can even be running windows)" downloads the updates, which then update the offline machine | [apt-offline](https://packages.debian.org/trixie/apt-offline) |

- **Three ways to deliver packages** (_inference_):
  - push `.deb` files over SSH and run `apt install ./file.deb`;
  - push a folder or bring a USB stick and point a `file:` source at it;
  - pull from an own repository when online.
- **The pin service, Lars's configuration and a Dashboard build** could each become a package with its own version. pi-gen could then install the same files into the image (_inference_).

### OS updates within a release

| Fact | Source |
|---|---|
| apt updates "the software, kernel, and stable firmware". Raspberry Pi recommends `full-upgrade` and checking free space first | [`os/updating.adoc` L7–L35](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/os/updating.adoc?plain=1#L7-L35) |
| Firmware updates come in the `raspi-firmware` package. `rpi-update` is for developers and testers only | [`os/updating.adoc` L7, L71](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/os/updating.adoc?plain=1#L7) |
| The boot partition is FAT, which "has no journal". Firmware, kernel and `config.txt` updates all write to it, and "a corrupted /boot partition can prevent the device from booting at all". The white paper suggests mounting it read-only and "only remounting it as read-write for the short periods when OS, firmware, or configuration updates actually need to be applied" | [White paper](https://pip.raspberrypi.com/documents/RP-003610-WP), "Protecting the boot partition" (p. 11) |

So an apt upgrade that touches the kernel or firmware carries the one risk that no folder-and-symlink trick removes: a power cut while `/boot/firmware` is being written (_inference from the white paper_).

### Pulling a GitHub Release when online

Covered in [Updating Lars's software without a laptop](https://github.com/jensdenbraber/ProjectLars/blob/research/software-updates-in-place/research/software-updates-in-place.md#b-the-pi-fetching-dashboard-builds):

- **How it works:** a small updater on a systemd timer fetches the Release zip, checks its SHA-256 digest, unpacks it into a new folder and swaps a symlink. Everything it needs is already in the image.
- **Safety:** the old build stays until the swap, and rollback is pointing the symlink back.
- **Limit:** it needs internet on the Pi. That research didn't cover a Pi that never gets internet.

The same updater could take its zip from a folder the laptop pushed, instead of from GitHub (_inference_).

### Image-based A/B updaters

All of these keep two copies of the system ("slots") and write the update into the one that isn't running.

#### Raspberry Pi's `tryboot`

| Fact | Source |
|---|---|
| The bootloader has "a one-shot flag which, if set, is cleared but causes `tryboot.txt` to be loaded instead of `config.txt`". "Since the flag is cleared before starting the firmware, a crash or reset will cause the original `config.txt` file to be loaded on the next reboot." Set with `sudo reboot '0 tryboot'` | [`bootflow-eeprom.adoc` L80–L89](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/raspberry-pi/bootflow-eeprom.adoc?plain=1#L80-L89) |
| "All Raspberry Pi models support `tryboot`, however, on Raspberry Pi 4 Model B revision 1.0 and 1.1 the EEPROM must not be write protected", because those boards keep the flag in the EEPROM | [`bootflow-eeprom.adoc` L91](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/raspberry-pi/bootflow-eeprom.adoc?plain=1#L91) |
| **`autoboot.txt`** in the first FAT partition picks the boot partition. With `tryboot_a_b=1` and a `[tryboot]` section, the switch happens per partition. The documented layout: partition 1 holds `autoboot.txt`, 2 and 3 are the A and B boot partitions, 4 and 5 the A and B root file systems, and 6 "an optional persistent data partition" | [`autoboot.adoc` L1–L62](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/config_txt/autoboot.adoc?plain=1#L1-L62) |
| The update flow: install into the other slot, `reboot "0 tryboot"`, check health. "If successful: Update `autoboot.txt` to swap the default and tryboot partitions". "If failed: Perform a normal reboot … The `tryboot` flag is automatically cleared, causing the system to revert" | [`autoboot.adoc` L64–L94](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/config_txt/autoboot.adoc?plain=1#L64-L94) |
| "The `autoboot.txt` file only controls which boot partition the bootloader selects. Building a resilient, production-ready A/B update system requires dedicated partition layouts … and update tooling." For that it points to Connect's A/B Boot Update and rpi-image-gen | [`autoboot.adoc` L7](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/config_txt/autoboot.adoc?plain=1#L7) |

pi-gen builds the two-partition layout shown above, not this six-partition one. A hand-built `tryboot` setup would mean a custom image layout plus an own update script (_inference_).

#### Raspberry Pi Connect's A/B boot update, with rpi-image-gen

| Fact | Source |
|---|---|
| Connect offers two kinds of update: a **script artefact** ("Runs a shell script as root", "No automatic recovery") and an **A/B boot update** ("Replaces the entire operating system", "The device automatically reverts to the previous working version"). A/B supports "Raspberry Pi 4 and later" and needs the device imaged once "with an A/B boot layout, which needs physical access" | [`connect/remote-update.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/services/connect/remote-update.adoc?plain=1) |
| A device can receive updates only if it's "Connected to the internet", linked to a Connect account and running `rpi-connect-ota` | [`connect/remote-update.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/services/connect/remote-update.adoc?plain=1) |
| Both the A/B image and the update artefacts (`.tar.zst`, "much smaller than the `.img` file") are built with **rpi-image-gen**, on a Raspberry Pi running Trixie. The Pi 4 needs `IGconf_device_layer=rpi4` | [`connect/ab-boot-update.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/services/connect/ab-boot-update.adoc?plain=1) |
| **An uploaded artefact is kept for two hours.** "The deployment only succeeds if the recipient device comes online and downloads the file within those two hours." "The recipient device doesn't have to be online when you deploy" | [`connect/deploy-update.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/services/connect/deploy-update.adoc?plain=1) |
| **Connect for Organisations** can point a deployment at a self-hosted artefact that doesn't expire, including a server on the local network or "a path on the recipient device itself, using a `file://` URI". Organisations start with "a free, four-week trial" and are then "billed monthly" | [`connect-for-organisations/remote-updates.adoc` L16–L28](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/services/connect-for-organisations/remote-updates.adoc?plain=1#L16-L28); [`organisations.adoc` L15](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/services/connect-for-organisations/organisations.adoc?plain=1#L15) |
| rpi-image-gen's example calls this "Raspberry Pi Connect's experimental remote update capability". Its layer sets `RPI_CONNECT_EXPERIMENTAL_OTA=t` | [`examples/ota/README.md`](https://github.com/raspberrypi/rpi-image-gen/blob/v2.9.0/examples/ota/README.md); [`rpi-connect-ota.yaml`](https://github.com/raspberrypi/rpi-image-gen/blob/v2.9.0/layer/rpi/device/services/rpi-connect-ota.yaml) |
| The A/B layout (`image-rota`) is GPT, for `cm4`, `pi4`, `cm5` or `pi5`. Defaults: a 96 MB boot and a 512 MB system partition per slot, the system partition as read-only **EROFS**, and a 1 GB "Writable data partition retained across slot rotations". All sizes are settable | [`image/gpt/ab_userdata/image.yaml`](https://github.com/raspberrypi/rpi-image-gen/blob/v2.9.0/image/gpt/ab_userdata/image.yaml) |

- **Even with a self-hosted artefact, the deployment is started from the Connect website**, so the Pi must reach Connect at least briefly (_inference from "Connect passes it to the recipient device"_).
- **A way to apply an A/B artefact locally, without Connect,** was not found in the docs.

#### RAUC

| Fact | Source |
|---|---|
| Supported boot loaders: "`barebox`, `grub`, `uboot`, `efi`, `custom`, `noop`". No Raspberry Pi `tryboot` backend | [`reference.rst` L97–L100](https://github.com/rauc/rauc/blob/v1.15.2/docs/reference.rst?plain=1#L97-L100) |
| Raspberry Pi examples exist for Yocto (`meta-rauc-raspberrypi`) and Buildroot (`br2rauc`, for the CM4) | [`examples.rst` L405–L434](https://github.com/rauc/rauc/blob/v1.15.2/docs/examples.rst?plain=1#L405-L434) |
| `rauc install` takes a local bundle file or, since RAUC 1.7, an HTTP(S) URL | [`basic.rst` L54–L57](https://github.com/rauc/rauc/blob/v1.15.2/docs/basic.rst?plain=1#L54-L57) |
| After installing, the system marks the boot with `rauc status mark-good` or `mark-bad`. "This handling is up to your bootloader", and a hardware watchdog is advised | [`basic.rst` L286–L312](https://github.com/rauc/rauc/blob/v1.15.2/docs/basic.rst?plain=1#L286-L312) |
| Debian trixie ships `rauc` 1.13 | [packages.debian.org](https://packages.debian.org/trixie/rauc) |

Driving `tryboot` from RAUC's `custom` backend may be possible, but no such integration was found in RAUC's docs (_not verified_).

#### Mender

| Fact | Source |
|---|---|
| mender-convert takes "a _complete disk image_" and generates "a new disk image with two rootfs partitions", with "a bootloader that supports booting either of the root partitions". Its Raspberry Pi configs are under `configs/raspberrypi/uboot/debian` | [Mender: convert a Debian image](https://docs.mender.io/system-updates-debian-family/convert-a-mender-debian-image); [mender-convert 5.3.1 configs](https://github.com/mendersoftware/mender-convert/tree/5.3.1/configs/raspberrypi) |
| Mender offers prebuilt converted images of "Raspberry Pi OS Trixie Lite 2026-10-06" for the Pi 4 and Pi 5, for an 8 GB card | [Mender: disk images](https://docs.mender.io/downloads/disk-images) |
| **Standalone mode:** "no Mender Server is used and the deployments are triggered at the device". `mender-update install <URI>` takes a file path, such as a USB stick, or a URL. After a reboot, `mender-update commit` makes it permanent | [Mender: standalone deployment](https://docs.mender.io/artifact-creation/standalone-deployment) |
| The client also has `rollback` ("Rollback current Artifact") and `resume` ("Resume an interrupted installation") | [`cli.cpp` L99–L120](https://github.com/mendersoftware/mender/blob/5.2.1/src/mender-update/cli/cli.cpp#L99-L120) |
| If the device reboots before the update is committed, "the bootloader knows that something went wrong and will roll back to the previous version". Mender aims to "recover from an update that fails, including loss of power". "You have to store all files that you modify on the devices in a separate partition" | [Mender: introduction](https://docs.mender.io/overview/introduction) |

Converting a pi-gen image with mender-convert, rather than a stock Raspberry Pi OS image, was not tried (_not verified_).

#### SWUpdate

| Fact | Source |
|---|---|
| "Double copy with fall-back": with two copies, "there is always a working copy even if the software update is interrupted or a power off occurs". On a power cut, "SWUpdate did not switch between stand-by and current copy. The same version of software, that was not touched by the update, is started again" | [`overview.rst` L158–L189, L289–L314](https://github.com/sbabic/swupdate/blob/2026.05.2/doc/source/overview.rst?plain=1#L158-L189) |
| Supported boot loaders: EFI Boot Guard, U-Boot, GRUB and a fake "Environment in RAM". No Raspberry Pi `tryboot` | [`bootloader_interface.rst` L10–L18](https://github.com/sbabic/swupdate/blob/2026.05.2/doc/source/bootloader_interface.rst?plain=1#L10-L18) |
| An **embedded web server** (from the Mongoose project) lets a browser upload an update, and progress is "notified to the operator's browser". Updates can also come from local storage, a hawkBit server or a download | [`swupdate.rst` L36, L382–L394](https://github.com/sbabic/swupdate/blob/2026.05.2/doc/source/swupdate.rst?plain=1#L382-L394); [packages.debian.org](https://packages.debian.org/trixie/swupdate) |
| Debian trixie ships `swupdate` 2024.12.1 | [packages.debian.org](https://packages.debian.org/trixie/swupdate) |

SWUpdate's upload page is the one route found that a Phone's browser could use with no extra software (_inference_).

### Containers

| Fact | Source |
|---|---|
| `docker image save` produces a tar with "all parent layers, and all tags + versions". Its example makes "a backup that can then be used with `docker load`". `--platform` saves only the given platforms | [Docker: image save](https://docs.docker.com/reference/cli/docker/image/save/) |
| On 64-bit Raspberry Pi OS, Docker says to follow its Debian instructions. Docker Engine 28 is the last major version for 32-bit Raspberry Pi OS | [Docker: install on Raspberry Pi OS](https://docs.docker.com/engine/install/raspberry-pi-os/) |
| `podman auto-update` rolls back only if the restart fails. Watchtower is archived | [Updating Lars's software without a laptop](https://github.com/jensdenbraber/ProjectLars/blob/research/software-updates-in-place/research/software-updates-in-place.md#building-blocks) |

- **What containers could and couldn't carry** (_inference_):
  - Mosquitto, Zigbee2MQTT, the web server and a pin service could each run in a container.
  - The kiosk browser runs in the Panel's desktop session, and the kernel, firmware and OS packages sit under any container. So containers would update only part of the Pi.
- **Offline**, an image would travel as a `docker save` tar on the laptop.
- **Power cut:** how Docker's image store behaves after a power cut during `docker load` was not researched.

### Zigbee2MQTT's own updater needs internet

- Zigbee2MQTT's Linux install is a `git clone` into `/opt/zigbee2mqtt` with `pnpm install` ([Zigbee2MQTT: Linux](https://www.zigbee2mqtt.io/guide/installation/01_linux.html)).
- **Its `update.sh`** stops the service, then runs `git fetch`, `git pull`, `pnpm i --frozen-lockfile` and `pnpm run build` in that folder, and starts the service again ([`update.sh`](https://github.com/Koenkk/zigbee2mqtt/blob/2.14.3/update.sh)).
- So **it needs internet on the Pi** (GitHub and the npm registry) and changes the running folder in place (_inference from the commands_). Offline, a new Zigbee2MQTT would have to arrive already built: pushed, packaged, as a container or in a new image (_inference_).

## 3. Comparison

| Option | Needs on the laptop | Needs on the Pi | Rollback | Power cut halfway | Drift | Rough effort |
|---|---|---|---|---|---|---|
| **Reflash the same card** | SD card reader, Imager (runs on Windows), the image file | Nothing: the card comes out | Write the previous image again, then restore the data | Happens on the laptop, with the Pi off. A half-written card doesn't boot until it's written again (_inference_) | None: the Pi is the image, except restored data | **S** per reflash once images exist, plus the data restore from [Pi data that survives a reflash](https://github.com/jensdenbraber/ProjectLars/issues/139) |
| **Reflash a second card and swap** (_inference_) | As above, plus a spare card | Swap the cards | Put the old card back | The old card is untouched | None | **S**, plus the data handover |
| **Push over SSH** (scp, rsync, a script) | OpenSSH client (built into Windows). rsync via WSL (_not verified_) | SSH on (`ENABLE_SSH`), a key. rsync is in the image | None built in. Kept copies (`--backup-dir`, versioned folders) | rsync: a mix of old and new files. New folder plus symlink swap: whole old or whole new | Drifts unless every push comes from a commit of `pi/` | **S** |
| **Ansible over SSH** | WSL with Ansible | Python 3 and SSH (both in the image) | None automatic. Re-run an older commit (_inference_) | Part of the tasks done. Running again finishes (_inference_) | `--check --diff` shows it. The same playbook might also build the image via the chroot connection (_inference_) | **M** |
| **Debian packages** (files, a `file:` folder, or an own repo) | Building `.deb`s (in CI or WSL). For an own repo: hosting and a signing key | dpkg and apt (in the image) | Install the older version, if kept | Package left half-installed. `dpkg --configure -a` finishes it. dpkg syncs before renaming | Versions visible. `dpkg --verify` checks files. The image can install the same `.deb`s | **M** (**M–L** with an own repo) |
| **OS packages** (apt online, or apt-offline) | apt-offline downloads on any online machine, even Windows | Internet, or `apt-offline` (not in the image) | `package=version`, if still available | As Debian packages. Kernel and firmware writes to FAT `/boot` can leave the Pi unbootable | The Pi's package versions move ahead of the image's (_inference_) | **S** per update |
| **Pull a GitHub Release** ([earlier research](https://github.com/jensdenbraber/ProjectLars/blob/research/software-updates-in-place/research/software-updates-in-place.md#options)) | Nothing | Internet. curl and unzip (in the image) | Point the symlink back | Whole old or whole new | Covers only what's released, such as the Dashboard | **S–M** |
| **Hand-built A/B with `tryboot`** | Building slot images | A/B layout (one more reflash), `autoboot.txt`, an own script | Automatic: the flag is one-shot | The running slot is untouched. The old slot boots | None, except the data partition | **L** (_judgement_) |
| **Connect A/B with rpi-image-gen** | rpi-image-gen on a Raspberry Pi running Trixie. A Connect account | A/B layout from rpi-image-gen (one more reflash), `rpi-connect-ota`. **Internet at each deployment** | "automatically reverts" | As `tryboot` | None, except the data partition | **L**, plus moving the image build from pi-gen to rpi-image-gen |
| **Mender, standalone** | mender-convert and Mender's artifact tool (where they run was not checked) | Converted A/B layout with U-Boot (one more reflash), Mender client | Automatic if not committed. `rollback` command | Designed to recover from power loss | None, except the data partition | **M–L** (_judgement_) |
| **RAUC or SWUpdate** | Building bundles | Package from Debian, plus a boot-loader integration not documented for Raspberry Pi OS | Boot-loader fallback | Double copy is power-off safe | None, except the data partition | **L** (_judgement_) |
| **Containers** | Docker to build and `docker save` | Docker or Podman (neither in the image) | Run the previous image tag (_inference_) | Not researched | Compose files in the repo, but the OS and the kiosk sit outside | **M–L** |

## 4. Which route can carry which kind of change

The map's [Updating Lars's Pi: in place or by reflash](https://github.com/jensdenbraber/ProjectLars/issues/138) asks which kind of change takes which route. This table only lists which routes **can** carry each kind (_inference from the facts above_).

| Kind of change | What it is on the Pi | Routes that can carry it |
|---|---|---|
| **A Dashboard build** | A folder of static files ([ADR 0001](https://github.com/jensdenbraber/ProjectLars/blob/a25ac63/docs/adr/0001-static-spa-asks-nothing-of-its-server.md)) | Any: a push with a symlink swap, a Release pull, a package, a container, A/B, a reflash |
| **The pin service** | A program plus a systemd unit ([The pin service: build or reuse, runtime and storage](https://github.com/jensdenbraber/ProjectLars/issues/100)) | A push or Ansible, a package (which can carry the unit), a container, A/B, a reflash |
| **Configuration** (Mosquitto, Zigbee2MQTT, the web server, the kiosk) | Files under `/etc` and in home folders | A push or Ansible, package conffiles (dpkg prompts if the file was changed on the Pi), A/B, a reflash |
| **A new Zigbee2MQTT version** | A Node.js app in `/opt/zigbee2mqtt` | Its `update.sh` only when online. Offline: a pushed or packaged build, a container, A/B, a reflash |
| **OS packages within a release** (security fixes, kernel, firmware) | Debian and Raspberry Pi packages | apt when online, apt-offline, A/B, a reflash |
| **A new major OS release** | The whole OS | A reflash (Raspberry Pi's advice), or an A/B update with a new image |

## 5. The overlay file system

### How raspi-config does it

| Fact | Source |
|---|---|
| Enabling it installs the `overlayroot` package if missing and adds `overlayroot=tmpfs` to the start of `cmdline.txt`. Disabling removes it from `cmdline.txt`. Both take effect at the next reboot | raspi-config [L3427–L3480](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L3427-L3480) |
| It refuses on 256 MB of RAM or less: "At least 512MB of RAM is recommended" | raspi-config [L3428–L3434](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L3428-L3434) |
| Write-protecting the boot partition is a separate option. It adds `ro` to the `/boot/firmware` line in `/etc/fstab`, and can't be changed "while an overlay file system is enabled" | raspi-config [L3482–L3496, L3548](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L3482-L3548) |
| Raspberry Pi's docs: "Any changes made to files outside of `/boot` while the system is running aren't permanently saved and disappear when you power off or reboot" | [`configuration/performance.adoc` L82–L110](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/configuration/performance.adoc?plain=1#L82-L110) |
| `overlayroot` (Debian trixie, from cloud-initramfs-tools) makes the initramfs "mount an overlayfs filesystem on top of a read-only root volume". With `tmpfs`, the writable layer is in RAM and "can grow to 1/2 available memory" | [packages.debian.org](https://packages.debian.org/trixie/overlayroot); [`overlayroot.conf` L8–L11](https://sources.debian.org/src/cloud-initramfs-tools/0.18.debian14/overlayroot/etc/overlayroot.conf/#L8) |
| **`recurse`, default 1:** "if set to 1, then all filesystems will be mounted read-only. if set to 0, only root will be set to read-only, and changes to other filesystems will be permenant" | [`overlayroot.conf` L85–L92](https://sources.debian.org/src/cloud-initramfs-tools/0.18.debian14/overlayroot/etc/overlayroot.conf/#L85) |
| FAT (`vfat`) entries in `fstab` are left as they are ("fs-unsupported"), so `/boot/firmware` stays as `fstab` mounts it | [`init-bottom/overlayroot` L371](https://sources.debian.org/src/cloud-initramfs-tools/0.18.debian14/overlayroot/scripts/init-bottom/overlayroot/#L371) |
| Swap lines are commented out by default, and "Swap *files* are always disabled" | [`overlayroot.conf` L79–L83](https://sources.debian.org/src/cloud-initramfs-tools/0.18.debian14/overlayroot/etc/overlayroot.conf/#L79) |
| Instead of RAM, the writable layer can be a device (`overlayroot=device:dev=LABEL=…`), which then keeps the changes | [`overlayroot.conf` L20–L38](https://sources.debian.org/src/cloud-initramfs-tools/0.18.debian14/overlayroot/etc/overlayroot.conf/#L20) |

### Power-cut safety against persistence

From Raspberry Pi's white paper, [Making a more resilient file system](https://pip.raspberrypi.com/documents/RP-003610-WP) (release 3, 7 Aug 2026):

- **What a power cut loses:** Linux caches writes in RAM, "and if power is lost between data being stored in the cache and it being written out, that data is lost". Writes that are in flight on the card can be corrupted (p. 5).
- **What ext4 protects:** its journal "protects the structural consistency of the file system", but "does not guarantee the content of an individual file that was being written". ext4 commits every 5 s by default (`commit=`) (pp. 7–8).
- **A read-only root** is "much more robust to corruption events" (p. 10).
- **raspi-config's overlay** keeps an ext4 root read-only with a RAM layer on top, "with all user changes being lost on reboot". The white paper notes it lacks the benefits of a natively read-only image (SquashFS or EROFS, which rpi-image-gen's A/B images use) (p. 10).
- **The recommended pattern** for data that must survive: "leave the rootfs untouched … and add a small, separate read-write partition purely for this data", on the card or on USB storage (p. 11).
- **The FAT boot partition** "by default remains read/write even when the rootfs is made read-only" and has no journal (p. 11).
- **Hardware:** a UPS lets the Pi shut down cleanly when power goes (p. 6).

So the overlay protects the card's root from the running Pi's writes. But it also throws away every write the Pi makes that isn't on a separate writable partition (_inference_):

- Zigbee2MQTT's database and any new pairing;
- Mosquitto's persistence, and with it History;
- the Pin mapping;
- logs;
- the clock file that `systemd-timesyncd` uses to resume the time after an offline boot (see [Serving the app and running a kiosk on a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/blob/research/pi-serving-and-kiosk/research/pi-serving-and-kiosk.md)). With the overlay on, an offline boot would resume from the time saved before the overlay was switched on.

And with the default `recurse=1`, a separate ext4 data partition listed in `fstab` gets a RAM layer too, so it only keeps its writes with `recurse=0` (_inference from the overlayroot source_).

### Updating with the overlay on

| Fact | Source |
|---|---|
| The `fstab` that overlayroot writes says: "To permanently modify this (or any other file), you should change-root into a writable view of the underlying filesystem using: `sudo overlayroot-chroot`" | [`init-bottom/overlayroot` L343–L350](https://sources.debian.org/src/cloud-initramfs-tools/0.18.debian14/overlayroot/scripts/init-bottom/overlayroot/#L343) |
| `overlayroot-chroot` remounts the read-only lower root (and any read-only mounts under it) read-write, bind-mounts only `/proc`, `/run` and `/sys`, runs the command in a chroot, then remounts read-only | [`overlayroot-chroot`](https://sources.debian.org/src/cloud-initramfs-tools/0.18.debian14/overlayroot/usr/sbin/overlayroot-chroot/) |
| raspi-config's disable step only edits `cmdline.txt` on the boot partition, which isn't under the overlay. So the overlay can be switched off while it's on, followed by a reboot | raspi-config [L3460–L3480](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L3460-L3480) |

That leaves two ways to update with the overlay on (_inference_):

- **`overlayroot-chroot` per change.** Files written there land on the card, but the running system keeps seeing its old view until the next reboot. Kernel and firmware updates inside it are doubtful, because `/boot/firmware` isn't mounted inside the chroot (_not verified_).
- **Off, reboot, update, on, reboot.** That's two extra reboots, and the card is writable for the whole update.

Either way, every in-place route above works only through one of these. With the overlay on, a push that skips them is silently undone at the next reboot (_inference_).

## 6. Drift: keeping the running Pi and `pi/` in step

| Fact | Source |
|---|---|
| pi-gen writes `/etc/rpi-issue` into the image, copies it to `/boot/firmware/issue.txt`, and writes an `.info` file next to the image with the same text, the firmware and kernel versions, and the full `dpkg -l` of the image. The 2026-11-30 image's `.info` names pi-gen commit `af8df1c…` and `stage4` | pi-gen [`export-image/05-finalise/01-run.sh` L69–L92](https://github.com/RPi-Distro/pi-gen/blob/af8df1c0e183ad3cdf015efa2be0c874f5b07edf/export-image/05-finalise/01-run.sh#L69-L92); [`.info`](https://downloads.raspberrypi.com/raspios_arm64/images/raspios_arm64-2026-11-30/2026-11-30-raspios-trixie-arm64.info) |
| rpi-image-gen's A/B images write an "Artefact version" into `/etc/rpi-issue` | [`connect/deploy-update.adoc`](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/services/connect/deploy-update.adoc?plain=1) |
| etckeeper stores `/etc` in git and "hooks into APT to automatically commit changes made to /etc during package upgrades" | [packages.debian.org](https://packages.debian.org/trixie/etckeeper) |
| `dpkg --verify` finds packaged files changed on the Pi. Ansible's `--check --diff` shows what a playbook would change | [dpkg(1)](https://manpages.debian.org/trixie/dpkg/dpkg.1.en.html); [Ansible: check mode](https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_checkmode.html) |

How each route behaves (_inference_):

- **Reflash and A/B:** the running Pi is rebuilt from the image every time, so it can't drift. The only drift is between two builds of the same `pi/` made on different days, because pi-gen installs whatever the package mirrors hold that day. Pinning that is [Building a Raspberry Pi OS image with pi-gen](https://github.com/jensdenbraber/ProjectLars/issues/130)'s question.
- **Push, Ansible and packages:** they stay in step only if every change starts in `pi/`, and the image builds from the same files, playbook or packages. A change typed on the Pi is the drift. Comparing the Pi's `dpkg -l` with the image's `.info`, `dpkg --verify` and etckeeper can show it.
- **apt upgrades on the Pi** move its package versions past the image's.
- **The overlay** removes most silent drift, because unsaved changes vanish at reboot. But it also loses a fix made by hand and never written back.

## Side findings for other tickets

- **The 2026-11-30 Raspberry Pi OS (64-bit) image has no Chromium and no Firefox.** It has `browser-choice` 0.4 and `rpd-applications` 1.39 instead ([package list](https://downloads.raspberrypi.com/raspios_arm64/images/raspios_arm64-2026-11-30/2026-11-30-raspios-trixie-arm64.info)). [Serving the app and running a kiosk on a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/issues/83) predicted this from `rpd-metas`. It matters for the kiosk in [Running the Dashboard on the Panel](https://github.com/jensdenbraber/ProjectLars/issues/89) and for what pi-gen installs in [What goes into the Pi's image, and how pi/ is laid out](https://github.com/jensdenbraber/ProjectLars/issues/142).
- **Raspberry Pi's own A/B tooling is rpi-image-gen, not pi-gen.** The `autoboot.txt` docs point to it for "an automated solution", and Connect's A/B updates are built with it. The map settled on pi-gen.

## What only Lars's Pi can answer

For [Survey the Pi and Panel in Lars](https://github.com/jensdenbraber/ProjectLars/issues/84), if not already on its list:

- **The Pi 4's board revision.** On revisions 1.0 and 1.1, `tryboot` needs the EEPROM to be writable.
- **The RAM size.** The overlay's RAM layer can grow to half of it.
- **The bootloader EEPROM version.**
- **The SD card:** size, speed class, and whether there's a spare.
- **Whether the overlay file system is on today** (`overlayroot=tmpfs` in `/proc/cmdline`).
- **Whether the Pi is a client or the access point of Lars's Wi-Fi.** A laptop must be able to reach it over SSH.

## Open gaps

- **Not tried on any Pi:**
  - `overlayroot-chroot` with an apt upgrade, especially of the kernel and firmware;
  - converting a pi-gen image with mender-convert;
  - a hand-built `tryboot` layout from pi-gen;
  - how long a reflash and its first boot take.
- **Connect's A/B updates without internet:** no documented way to apply an rpi-image-gen artefact locally was found.
- **RAUC or SWUpdate driving `tryboot`:** not found in their docs.
- **Imager's zero-block skipping** for a custom image with verification on: not verified, so the write time may be shorter than size ÷ speed.
- **rsync from Windows** (WSL or a port): not verified.
- **Docker's image store after a power cut** during `docker load`: not researched.
- **systemd-sysupdate,** another image-based updater, was not researched: the ticket didn't list it.
- **Nothing was run on Lars's Pi.**
