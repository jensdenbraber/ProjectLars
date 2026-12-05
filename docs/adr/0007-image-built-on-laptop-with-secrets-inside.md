---
status: accepted
---

# The Pi's image is built by hand on the laptop, with Lars's secrets inside, and never published

Lars's Pi runs an image that pi-gen builds on the laptop, in Docker from a WSL 2 distro, from committed files only. The image holds Lars's secrets, read from a git-ignored `secrets.env`: the Wi-Fi name and password, the Pi login's console password, Zigbee2MQTT's network key and PAN IDs, and the Pi's fixed SSH host keys. A freshly flashed card joins Lars's Wi-Fi and resumes the Zigbee network with nothing entered at flash time. The image is never uploaded. The last good one stays on the laptop, outside the repo, for rollback. GitHub builds the same image only as a check, from the placeholders in the committed `secrets.example.env`, and throws it away.

A reader may wonder why there's no CI-built image to download, and why the secrets are baked in. Raspberry Pi OS can take Wi-Fi and a user at flash time, through an Imager manifest or cloud-init files on the card, so CI could publish an image without secrets. We wanted a card that's complete as flashed: every Lars program installed and set up, already on Lars's Wi-Fi. An image like that is as secret as the Wi-Fi password, and this repo is public. A Release asset is public, and a workflow artifact can be downloaded by any signed-in GitHub user. So the image is built where the secrets are. A trial on the laptop built a stock Lite image in about 29 minutes, emulated, under Docker Desktop.

## Considered options

- **GitHub builds an image without secrets and publishes it on a Release,** with Wi-Fi and the rest added at flash time: each flash would need the secrets entered again, and nothing downloads a Release otherwise.
- **Both routes side by side:** GitHub for public images, the laptop for Lars's.
- **GitHub builds with Actions secrets and publishes the image encrypted.**
- **rpi-image-gen instead of pi-gen:** Raspberry Pi's own A/B update route is built on it, and that route isn't used ([ADR 0008](0008-files-pushed-packages-by-reflash.md)).

## Consequences

- Only the laptop can build an image for Lars. It needs the WSL 2 Debian distro and Docker Desktop, and memory-heavy apps closed: during the trial, Windows grew its page file until C: had 2 GB left.
- `secrets.env` and the SSH keys are backed up in a password manager. Without the Zigbee values, no image matches the paired Sensors.
- A changed secret reaches the Pi only with a new image.
- Every image carries the same SSH host keys, so both cards answer with the same key.
- The stages must build from whichever secrets file they're given, so that CI's check build runs them too.
- If the laptop can no longer build the image, this decision reopens.

Decided in [Where the Pi's image gets built](https://github.com/jensdenbraber/ProjectLars/issues/136), with [Lars's secrets: what they are, where they're kept, and the firmware's](https://github.com/jensdenbraber/ProjectLars/issues/137) and [Trial pi-gen build on the laptop](https://github.com/jensdenbraber/ProjectLars/issues/146).
