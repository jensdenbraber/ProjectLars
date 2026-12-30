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
└── build.sh      assemble, then build the image with pi-gen
```

So far the image is Raspberry Pi OS Lite with the login `pi`, Lars's fixed SSH host key, Lars's Wi-Fi (`secrets.env`, a root-only NetworkManager connection), a persistent journal capped at 100 MB, the hardware watchdog (15 s), zram and no swap on the card, GPIO4 held low at boot (`gpio=4=ip,pd`), and one release folder: `/opt/lars/releases/<commit>/`, with `/opt/lars/current` linking to it.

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

## What a Pi program needs

- A numbered `image/stage-lars/<NN>-<program>/` folder that installs its packages, creates its no-login user and enables its `lars-*.service` units.
- A `files/<program>/` folder with:
  - `links`: one line per fixed path on the Pi, `<path on the Pi> <file in this folder>`. The image creates each as a symlink into `/opt/lars/current/files/<program>/`.
  - `restart`: the units to restart when this folder changes.
  - `keep`, if the program keeps data: its paths under `/var/lib/` to carry at a card swap.
- A line in `assemble.sh`, if it has code of its own.

## CI

`pi.yml` runs `build.sh --test` on the arm64 runner when `pi/**` or `secrets.example.env` change. The image is thrown away. It has no schedule.
