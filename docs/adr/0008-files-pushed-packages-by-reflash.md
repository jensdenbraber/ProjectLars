---
status: accepted
---

# Lars's Pi gets its files by push, and packages, the OS and secrets by reflash

Files kept in the repo are pushed from the laptop to the running Pi over SSH, with `pi/push.sh`. That covers the Dashboard build, the pin service's and the backlight program's code, and the configuration of Mosquitto, Zigbee2MQTT, nginx, the kiosk and the systemd units. A push takes one commit, never the working tree. It lands as a new folder, `/opt/lars/releases/<commit>/`, and goes live with one atomic swap of the `/opt/lars/current` symlink, into which every fixed path on the Pi links. Rolling back swaps the link back to the previous folder. Everything else (packages, the OS and kernel, secrets) changes only with a new image. That image is flashed onto the spare card, and the old card stays as the fallback. apt never runs on the Pi. The overlay file system is off.

A reader may wonder why a Pi that's sometimes online never runs `apt upgrade`, and why it has no A/B updater. Lars is usually offline and can't be reached from outside its own Wi-Fi, so updates come from the laptop on that Wi-Fi. Most changes are to Lars's own files. A push of them needs nothing new on the Pi, since SSH and rsync are already in the image, and a power cut during a push leaves the running version intact. Reflashing for every change would cost a laptop build each time. apt on the Pi would let its packages drift from the image, and kernel updates write the FAT boot partition, which a power cut can corrupt. An A/B updater survives a bad update by itself, but each one needs a reflash for its partition layout, and Raspberry Pi's own is built on rpi-image-gen, not pi-gen. Two cards taking turns give a fallback with a card swap. The overlay file system would drop every write at reboot unless the data sat on a separate partition. With a writable root and ext4's journal, pairings, the Pin mapping and History survive a reboot. The spare card covers a card that corrupts anyway.

## Considered options

- **Reflashing for every change.**
- **apt upgrade on the Pi when it's online.**
- **Pushing as Debian packages, with Ansible, or with a PowerShell script.**
- **An A/B updater:** see above.
- **The overlay file system with a separate data partition.**
- **One card, reflashed in place:** no fallback in the camper.

## Consequences

- OS security updates wait for the next reflash, and reflashes have no schedule.
- Every lasting change starts as a commit. A hand edit on the Pi is only for trying something out: the next push or reflash undoes it.
- Each new image is built from the commit the Pi runs, or a later one, so a new card never undoes a push.
- Files the Pi writes itself stay outside the release folder, under `/var/lib/`. At a card swap, the laptop carries what each program lists in its `pi/files/<program>/keep` file, and `push.sh` pulls a copy of the same files before every push.
- pi-gen doesn't pin packages, so a later image may carry newer versions.
- Revisit the overlay file system if a card ever corrupts.
- The Pi fetching updates by itself when online, not yet designed, would replace this decision.

Decided in [Updating Lars's Pi: in place or by reflash](https://github.com/jensdenbraber/ProjectLars/issues/138), with [Pi data that survives a reflash](https://github.com/jensdenbraber/ProjectLars/issues/139) and [What goes into the Pi's image, and how pi/ is laid out](https://github.com/jensdenbraber/ProjectLars/issues/142).
